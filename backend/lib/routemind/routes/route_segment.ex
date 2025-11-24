defmodule Routemind.Routes.RouteSegment do
  @moduledoc """
  Ecto schema for the `route_segments` table.

  A RouteSegment represents one leg of a vehicle's journey — from one stop
  to the next. Segments are created by the optimizer and updated in real time
  as the vehicle progresses through its route.

  `actual_arrival` and `actual_departure` are recorded when the driver app
  (or GPS fence logic) confirms arrival/departure at the stop.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  @valid_statuses ~w(pending in_transit arrived departed skipped)

  schema "route_segments" do
    field :sequence_number, :integer
    field :distance_m, :integer
    field :duration_s, :integer
    field :geometry, Geo.PostGIS.Geometry
    field :planned_arrival, :utc_datetime_usec
    field :planned_departure, :utc_datetime_usec
    field :actual_arrival, :utc_datetime_usec
    field :actual_departure, :utc_datetime_usec
    field :status, :string, default: "pending"

    belongs_to :route, Routemind.Routes.Route
    belongs_to :vehicle, Routemind.Vehicles.Vehicle
    belongs_to :driver, Routemind.Drivers.Driver
    belongs_to :from_stop, Routemind.Stops.Stop, foreign_key: :from_stop_id
    belongs_to :to_stop, Routemind.Stops.Stop, foreign_key: :to_stop_id

    has_many :eta_predictions, Routemind.ETA.Prediction, foreign_key: :route_segment_id

    timestamps()
  end

  def arrive_changeset(segment) do
    now = DateTime.utc_now()
    segment
    |> change(%{status: "arrived", actual_arrival: now})
    |> validate_inclusion(:status, @valid_statuses)
  end

  def depart_changeset(segment) do
    now = DateTime.utc_now()
    segment
    |> change(%{status: "departed", actual_departure: now})
    |> validate_inclusion(:status, @valid_statuses)
  end

  def skip_changeset(segment) do
    segment
    |> change(%{status: "skipped"})
    |> validate_inclusion(:status, @valid_statuses)
  end
end
