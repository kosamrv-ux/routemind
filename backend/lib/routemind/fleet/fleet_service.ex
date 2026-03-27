defmodule Routemind.Fleet.FleetService do
  @moduledoc """
  Extracted fleet-level aggregation service.

  Previously, fleet summary and KPI computations were scattered across:
    - FleetController.index/2 (ad-hoc DB queries)
    - FleetKpiWorker.perform/1 (nightly job)
    - Analytics.compute_daily_summary/2 (analytics context)

  This extraction centralises all fleet-level reads into a single module,
  enabling consistent caching behaviour (CacheWarmer calls this module) and
  making the logic testable without HTTP context.

  Functions here are read-only aggregations. Mutations stay in Routemind.Fleets.
  """

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Routes.Route
  alias Routemind.Vehicles.Vehicle
  alias Routemind.Drivers.Driver

  @doc """
  Compute real-time fleet summary for the dashboard header.

  Returns a map with:
    - active_routes: count of dispatched + in_progress routes
    - vehicles_in_service: count of vehicles with current_route_id set
    - drivers_on_duty: count of drivers with status 'on_duty'
    - stops_remaining_today: count of pending stops on today's routes
    - on_time_rate_today: percentage of stops completed on time today (0–100)
  """
  def compute_fleet_summary(fleet_id) do
    today = Date.utc_today()

    %{
      active_routes:          count_active_routes(fleet_id),
      vehicles_in_service:    count_vehicles_in_service(fleet_id),
      drivers_on_duty:        count_drivers_on_duty(fleet_id),
      stops_remaining_today:  count_remaining_stops_today(fleet_id, today),
      on_time_rate_today:     compute_on_time_rate(fleet_id, today)
    }
  end

  @doc "Count routes in dispatched or in_progress state."
  def count_active_routes(fleet_id) do
    from(r in Route,
      where: r.fleet_id == ^fleet_id,
      where: r.status in ["dispatched", "in_progress"],
      where: is_nil(r.archived_at),
      select: count(r.id)
    )
    |> Repo.one()
    |> Kernel.||(0)
  end

  @doc "Count vehicles actively on routes."
  def count_vehicles_in_service(fleet_id) do
    from(v in Vehicle,
      where: v.fleet_id == ^fleet_id,
      where: not is_nil(v.current_route_id),
      where: v.status in ["dispatched", "in_progress"],
      select: count(v.id)
    )
    |> Repo.one()
    |> Kernel.||(0)
  end

  @doc "Count drivers currently on duty."
  def count_drivers_on_duty(fleet_id) do
    from(d in Driver,
      where: d.fleet_id == ^fleet_id,
      where: d.status == "on_duty",
      select: count(d.id)
    )
    |> Repo.one()
    |> Kernel.||(0)
  end

  @doc "Count pending stops on today's routes."
  def count_remaining_stops_today(fleet_id, date \\ Date.utc_today()) do
    from(s in Routemind.Stops.Stop,
      join: r in Route,
      on: r.id == s.route_id,
      where: r.fleet_id == ^fleet_id,
      where: r.planned_date == ^date,
      where: s.status in ["pending", "attempted"],
      select: count(s.id)
    )
    |> Repo.one()
    |> Kernel.||(0)
  end

  @doc "Percentage of stops completed on-time for a given date (0–100, rounded to 1dp)."
  def compute_on_time_rate(fleet_id, date \\ Date.utc_today()) do
    result =
      from(s in Routemind.Stops.Stop,
        join: r in Route,
        on: r.id == s.route_id,
        where: r.fleet_id == ^fleet_id,
        where: r.planned_date == ^date,
        where: s.status == "delivered",
        select: %{
          total: count(s.id),
          on_time: sum(
            fragment("CASE WHEN ? <= ? THEN 1 ELSE 0 END",
              s.arrived_at, s.planned_arrival
            )
          )
        }
      )
      |> Repo.one()

    case result do
      %{total: total, on_time: on_time} when total > 0 ->
        Float.round(on_time / total * 100, 1)
      _ ->
        nil
    end
  end

  @doc """
  List vehicles for the live map, ordered by status relevance.

  Uses VehicleQueries.for_fleet_map/1 to avoid N+1 GPS position queries.
  """
  def live_map_vehicles(fleet_id) do
    Routemind.Queries.VehicleQueries.for_fleet_map(fleet_id)
    |> Repo.all()
  end
end
