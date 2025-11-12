defmodule Routemind.GPS.Event do
  @moduledoc """
  Ecto schema for the `gps_events` partitioned table.

  GPS events are immutable — once written they are never updated. The table is
  partitioned by `recorded_at` (monthly ranges) so old data can be archived by
  detaching partitions without locking the table.

  `raw_payload` retains the original device JSON for debugging and replay.
  Derived fields (speed_kmh, heading_deg) may be computed from sequential
  events if the device does not supply them directly.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "gps_events" do
    field :id, :integer, primary_key: true
    field :vehicle_id, :binary_id
    field :fleet_id, :binary_id
    field :position, Geo.PostGIS.Geometry
    field :altitude_m, :decimal
    field :speed_kmh, :decimal
    field :heading_deg, :decimal
    field :accuracy_m, :decimal
    field :hdop, :decimal
    field :satellite_count, :integer
    field :recorded_at, :utc_datetime_usec
    field :received_at, :utc_datetime_usec
    field :raw_payload, :map
  end

  @required_fields ~w(vehicle_id fleet_id position recorded_at)a
  @optional_fields ~w(altitude_m speed_kmh heading_deg accuracy_m hdop satellite_count raw_payload)a

  def changeset(event, attrs) do
    event
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_position_bounds()
    |> validate_number(:speed_kmh, greater_than_or_equal_to: 0, less_than: 300)
    |> validate_number(:heading_deg, greater_than_or_equal_to: 0, less_than: 360)
    |> validate_number(:accuracy_m, greater_than_or_equal_to: 0)
    |> validate_not_future(:recorded_at)
  end

  @doc """
  Build a `%Geo.Point{}` from lat/lng floats for use in changesets.
  The SRID 4326 = WGS84 (standard GPS coordinate system).
  """
  def build_point(lat, lng) when is_number(lat) and is_number(lng) do
    %Geo.Point{coordinates: {lng, lat}, srid: 4326}
  end

  defp validate_position_bounds(changeset) do
    case get_change(changeset, :position) do
      nil -> changeset
      %Geo.Point{coordinates: {lng, lat}} ->
        cond do
          lat < -90 or lat > 90 ->
            add_error(changeset, :position, "latitude must be between -90 and 90")
          lng < -180 or lng > 180 ->
            add_error(changeset, :position, "longitude must be between -180 and 180")
          true ->
            changeset
        end
      _ ->
        add_error(changeset, :position, "must be a valid Point geometry")
    end
  end

  defp validate_not_future(changeset, field) do
    case get_change(changeset, field) do
      nil -> changeset
      dt ->
        if DateTime.compare(dt, DateTime.add(DateTime.utc_now(), 60, :second)) == :gt do
          add_error(changeset, field, "cannot be more than 60 seconds in the future")
        else
          changeset
        end
    end
  end
end
