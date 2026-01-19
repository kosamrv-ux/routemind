defmodule Routemind.Fleet.Maintenance do
  @moduledoc """
  Vehicle maintenance schedule tracking.

  Tracks scheduled and completed maintenance events (oil changes, tire
  rotation, brake inspection, etc.) and raises Oban jobs when a vehicle
  approaches a mileage or time-based service interval.

  Service rules are configured per fleet and stored in the
  maintenance_schedules table. Each rule has:
    - interval_km  — trigger when odometer exceeds last_service_km + interval_km
    - interval_days — trigger when today exceeds last_service_date + interval_days
    (whichever comes first triggers the alert)
  """

  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Routemind.Repo

  @service_types ~w(oil_change tire_rotation brake_inspection annual_inspection
                    transmission fluid_check battery_check registration)a

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "maintenance_records" do
    field :service_type, Ecto.Enum, values: @service_types
    field :odometer_km, :float
    field :performed_at, :date
    field :next_service_km, :float
    field :next_service_date, :date
    field :technician, :string
    field :shop_name, :string
    field :cost_usd, :decimal
    field :notes, :string

    belongs_to :vehicle, Routemind.Vehicle
    belongs_to :fleet, Routemind.Fleet.Fleet

    timestamps()
  end

  def changeset(record, attrs) do
    record
    |> cast(attrs, [
      :service_type,
      :odometer_km,
      :performed_at,
      :next_service_km,
      :next_service_date,
      :technician,
      :shop_name,
      :cost_usd,
      :notes,
      :vehicle_id,
      :fleet_id
    ])
    |> validate_required([:service_type, :odometer_km, :performed_at, :vehicle_id])
    |> validate_number(:odometer_km, greater_than_or_equal_to: 0)
  end

  def create(attrs) do
    %__MODULE__{}
    |> changeset(attrs)
    |> Repo.insert()
  end

  def list_for_vehicle(vehicle_id) do
    Repo.all(
      from m in __MODULE__,
        where: m.vehicle_id == ^vehicle_id,
        order_by: [desc: m.performed_at]
    )
  end

  def last_service(vehicle_id, service_type) do
    Repo.one(
      from m in __MODULE__,
        where: m.vehicle_id == ^vehicle_id and m.service_type == ^service_type,
        order_by: [desc: m.performed_at],
        limit: 1
    )
  end

  @doc """
  Check all vehicles in a fleet for overdue maintenance.
  Returns a list of %{vehicle_id, service_type, overdue_reason} maps.
  """
  def overdue_vehicles(fleet_id) do
    today = Date.utc_today()

    vehicles_with_odometer =
      Repo.all(
        from v in Routemind.Vehicle,
          where: v.fleet_id == ^fleet_id and v.status == :active,
          select: {v.id, v.odometer_km}
      )

    Enum.flat_map(vehicles_with_odometer, fn {vehicle_id, odometer} ->
      check_vehicle_overdue(vehicle_id, odometer, today)
    end)
  end

  defp check_vehicle_overdue(vehicle_id, odometer, today) do
    @service_types
    |> Enum.filter_map(
      fn st -> last_service(vehicle_id, st) end,
      fn service ->
        km_overdue =
          service.next_service_km && odometer && odometer > service.next_service_km

        date_overdue =
          service.next_service_date &&
            Date.compare(today, service.next_service_date) == :gt

        if km_overdue || date_overdue do
          reason =
            cond do
              km_overdue && date_overdue -> "overdue by km and date"
              km_overdue -> "odometer #{odometer} km exceeds service at #{service.next_service_km} km"
              true -> "past service date #{service.next_service_date}"
            end

          %{
            vehicle_id: vehicle_id,
            service_type: service.service_type,
            overdue_reason: reason
          }
        end
      end
    )
    |> Enum.reject(&is_nil/1)
  end
end
