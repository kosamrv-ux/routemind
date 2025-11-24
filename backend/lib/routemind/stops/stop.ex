defmodule Routemind.Stops.Stop do
  @moduledoc """
  Ecto schema for the `stops` table.

  Stops are reusable across routes — a warehouse address is registered once
  and referenced by any route that delivers to it. The `location` column is
  a PostGIS Point geometry, indexed with GIST for spatial queries.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  @valid_types ~w(depot pickup delivery waypoint)

  schema "stops" do
    field :name, :string
    field :stop_type, :string
    field :location, Geo.PostGIS.Geometry
    field :address_line1, :string
    field :address_line2, :string
    field :city, :string
    field :state_province, :string
    field :postal_code, :string
    field :country_code, :string
    field :contact_name, :string
    field :contact_phone, :string
    field :contact_notes, :text
    field :demand_kg, :decimal, default: Decimal.new(0)
    field :demand_volume_m3, :decimal
    field :time_window_open, :utc_datetime_usec
    field :time_window_close, :utc_datetime_usec
    field :service_time_s, :integer, default: 300
    field :priority, :integer, default: 5

    belongs_to :fleet, Routemind.Fleets.Fleet

    timestamps()
  end

  def create_changeset(stop, attrs) do
    stop
    |> cast(attrs, ~w(fleet_id name stop_type location address_line1 address_line2
                      city state_province postal_code country_code contact_name
                      contact_phone contact_notes demand_kg demand_volume_m3
                      time_window_open time_window_close service_time_s priority)a)
    |> validate_required(~w(fleet_id name stop_type location)a)
    |> validate_length(:name, min: 2, max: 255)
    |> validate_inclusion(:stop_type, @valid_types)
    |> validate_number(:demand_kg, greater_than_or_equal_to: 0)
    |> validate_number(:service_time_s, greater_than_or_equal_to: 0, less_than_or_equal_to: 7200)
    |> validate_number(:priority, greater_than_or_equal_to: 1, less_than_or_equal_to: 10)
    |> validate_time_window()
    |> foreign_key_constraint(:fleet_id)
  end

  def update_changeset(stop, attrs) do
    stop
    |> cast(attrs, ~w(name address_line1 address_line2 city state_province postal_code
                      contact_name contact_phone contact_notes demand_kg demand_volume_m3
                      time_window_open time_window_close service_time_s priority)a)
    |> validate_length(:name, min: 2, max: 255)
    |> validate_number(:demand_kg, greater_than_or_equal_to: 0)
    |> validate_time_window()
  end

  @doc "Returns the stop's coordinates as {lat, lng}."
  def coordinates(%__MODULE__{location: %Geo.Point{coordinates: {lng, lat}}}), do: {lat, lng}
  def coordinates(%__MODULE__{}), do: nil

  defp validate_time_window(changeset) do
    open = get_field(changeset, :time_window_open)
    close = get_field(changeset, :time_window_close)

    if open && close && DateTime.compare(close, open) != :gt do
      add_error(changeset, :time_window_close, "must be after time_window_open")
    else
      changeset
    end
  end
end
