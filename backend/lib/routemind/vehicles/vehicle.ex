defmodule Routemind.Vehicles.Vehicle do
  @moduledoc """
  Ecto schema for the `vehicles` table.

  Vehicles are the physical assets being tracked. `last_position` is kept
  current by the VehicleProcess GenServer (via GPS event processing) and is
  denormalized here for fast nearest-vehicle queries via the GIST index.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  @valid_types ~w(van box_truck semi flatbed refrigerated motorcycle)
  @valid_statuses ~w(available dispatched in_transit maintenance retired)
  @valid_fuel_types ~w(diesel petrol electric hybrid cng)

  schema "vehicles" do
    field :vin, :string
    field :plate_number, :string
    field :make, :string
    field :model, :string
    field :year, :integer
    field :vehicle_type, :string
    field :capacity_kg, :decimal
    field :capacity_volume_m3, :decimal
    field :fuel_type, :string, default: "diesel"
    field :fuel_efficiency_l100km, :decimal
    field :last_position, Geo.PostGIS.Geometry
    field :last_gps_at, :utc_datetime_usec
    field :current_route_id, :binary_id
    field :odometer_km, :decimal
    field :status, :string, default: "available"
    field :telematics_device_id, :string

    belongs_to :fleet, Routemind.Fleets.Fleet
    belongs_to :current_driver, Routemind.Drivers.Driver, foreign_key: :current_driver_id

    has_many :route_segments, Routemind.Routes.RouteSegment
    has_many :gps_events, Routemind.GPS.Event
    has_many :eta_predictions, Routemind.ETA.Prediction

    timestamps()
  end

  def create_changeset(vehicle, attrs) do
    vehicle
    |> cast(attrs, ~w(fleet_id vin plate_number make model year vehicle_type
                      capacity_kg capacity_volume_m3 fuel_type fuel_efficiency_l100km
                      odometer_km telematics_device_id)a)
    |> validate_required(~w(fleet_id vehicle_type capacity_kg)a)
    |> validate_inclusion(:vehicle_type, @valid_types)
    |> validate_inclusion(:fuel_type, @valid_fuel_types)
    |> validate_number(:capacity_kg, greater_than: 0)
    |> validate_number(:capacity_volume_m3, greater_than: 0)
    |> validate_vin_format()
    |> unique_constraint(:vin, name: :vehicles_vin_index)
    |> foreign_key_constraint(:fleet_id)
  end

  def update_changeset(vehicle, attrs) do
    vehicle
    |> cast(attrs, ~w(plate_number make model year capacity_kg capacity_volume_m3
                      fuel_type fuel_efficiency_l100km odometer_km telematics_device_id status)a)
    |> validate_inclusion(:vehicle_type, @valid_types)
    |> validate_inclusion(:fuel_type, @valid_fuel_types)
    |> validate_inclusion(:status, @valid_statuses)
    |> validate_number(:capacity_kg, greater_than: 0)
  end

  @doc """
  Changeset for GPS position updates. Only touches position fields,
  validated to prevent accidental overwrite of configuration fields.
  """
  def position_changeset(vehicle, attrs) do
    vehicle
    |> cast(attrs, ~w(last_position last_gps_at status current_driver_id current_route_id)a)
    |> validate_inclusion(:status, @valid_statuses)
  end

  # VIN must be exactly 17 alphanumeric characters (ISO 3779)
  defp validate_vin_format(changeset) do
    case get_change(changeset, :vin) do
      nil ->
        changeset

      vin ->
        if Regex.match?(~r/\A[A-HJ-NPR-Z0-9]{17}\z/, String.upcase(vin)) do
          put_change(changeset, :vin, String.upcase(vin))
        else
          add_error(changeset, :vin, "must be a valid 17-character VIN (ISO 3779)")
        end
    end
  end
end
