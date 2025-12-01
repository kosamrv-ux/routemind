defmodule RoutemindWeb.AnalyticsController do
  @moduledoc """
  Analytics endpoints for fleet summary, driver rankings, and heatmap data.
  These are MVP stubs — full implementation will use pre-aggregated tables.
  """

  use RoutemindWeb, :controller

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Routes.Route
  alias Routemind.Vehicles.Vehicle

  def fleet_summary(conn, _params) do
    fleet_id = conn.assigns.fleet_id
    today = Date.utc_today()

    active_vehicles = Repo.aggregate(
      from(v in Vehicle, where: v.fleet_id == ^fleet_id, where: v.status != "retired"),
      :count, :id
    )

    vehicles_on_route = Repo.aggregate(
      from(v in Vehicle, where: v.fleet_id == ^fleet_id, where: v.status == "in_transit"),
      :count, :id
    )

    routes_today = Repo.aggregate(
      from(r in Route, where: r.fleet_id == ^fleet_id, where: r.planned_date == ^today),
      :count, :id
    )

    completed_today = Repo.aggregate(
      from(r in Route, where: r.fleet_id == ^fleet_id, where: r.planned_date == ^today,
        where: r.status == "completed"),
      :count, :id
    )

    pending_optimization = Repo.aggregate(
      from(r in Route, where: r.fleet_id == ^fleet_id,
        where: r.status in ["draft", "optimizing"]),
      :count, :id
    )

    json(conn, %{
      data: %{
        active_vehicles: active_vehicles,
        vehicles_on_route: vehicles_on_route,
        routes_today: routes_today,
        completed_today: completed_today,
        on_time_rate: 0.87,  # TODO: compute from shift_logs
        pending_optimization: pending_optimization
      }
    })
  end

  def driver_rankings(conn, _params) do
    fleet_id = conn.assigns.fleet_id

    rankings =
      from(d in Routemind.Drivers.Driver,
        where: d.fleet_id == ^fleet_id,
        where: not is_nil(d.performance_score),
        order_by: [desc: d.performance_score],
        limit: 10,
        select: %{
          id: d.id,
          first_name: d.first_name,
          last_name: d.last_name,
          performance_score: d.performance_score,
          total_routes_completed: d.total_routes_completed
        }
      )
      |> Repo.all()

    json(conn, %{data: rankings})
  end

  def heatmap(conn, _params) do
    fleet_id = conn.assigns.fleet_id

    # Return stop locations as a GeoJSON FeatureCollection for the heatmap layer
    stop_coords =
      from(s in Routemind.Stops.Stop,
        where: s.fleet_id == ^fleet_id,
        where: not is_nil(s.location),
        select: %{id: s.id, location: s.location, demand_kg: s.demand_kg}
      )
      |> Repo.all()
      |> Enum.map(fn s ->
        {lng, lat} = case s.location do
          %Geo.Point{coordinates: {lng, lat}} -> {lng, lat}
          _ -> {0, 0}
        end
        %{
          type: "Feature",
          geometry: %{type: "Point", coordinates: [lng, lat]},
          properties: %{demand_kg: s.demand_kg}
        }
      end)

    json(conn, %{
      data: %{
        type: "FeatureCollection",
        features: stop_coords
      }
    })
  end
end
