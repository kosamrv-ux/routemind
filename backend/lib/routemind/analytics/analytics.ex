defmodule Routemind.Analytics do
  @moduledoc """
  Consolidated analytics context.

  Previously, analytics queries were scattered across:
    - AnalyticsController (inline Ecto queries)
    - FleetKpiWorker (duplicate aggregation logic)
    - DriversContext (performance metrics mixed with CRUD)

  This module centralizes all analytics query functions. The KPI worker
  calls functions from here instead of duplicating SQL. The controller
  delegates to this module. The result is a single source of truth for
  fleet performance data.
  """

  import Ecto.Query
  alias Routemind.Repo

  # ── Fleet summary ─────────────────────────────────────────────────────────

  @doc """
  Return high-level fleet summary for the given time window.
  Reads from the Redis KPI cache if available; falls back to live query.
  """
  def fleet_summary(fleet_id, opts \\ []) do
    window_hours = Keyword.get(opts, :window_hours, 24)

    case read_from_cache(fleet_id) do
      {:ok, cached} -> {:ok, cached}
      :miss -> {:ok, compute_fleet_summary(fleet_id, window_hours)}
    end
  end

  @doc "Return live fleet summary computed directly from the database."
  def compute_fleet_summary(fleet_id, window_hours \\ 24) do
    since = DateTime.add(DateTime.utc_now(), -window_hours * 3600, :second)

    %{
      routes_dispatched: count_routes(fleet_id, since, :any),
      routes_completed: count_routes(fleet_id, since, :completed),
      routes_failed: count_routes(fleet_id, since, :failed),
      stops_delivered: count_stops(fleet_id, since, :completed),
      avg_route_duration_min: avg_route_duration(fleet_id, since),
      on_time_delivery_rate: on_time_rate(fleet_id, since),
      active_vehicles: count_active_vehicles(fleet_id),
      drivers_on_duty: count_on_duty_drivers(fleet_id),
      window_hours: window_hours,
      computed_at: DateTime.utc_now()
    }
  end

  # ── Driver rankings ───────────────────────────────────────────────────────

  @doc """
  Rank drivers by on-time delivery rate for the given fleet and time window.
  Returns a list of %{driver_id, name, on_time_rate, stops_completed} maps.
  """
  def driver_rankings(fleet_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 20)
    window_hours = Keyword.get(opts, :window_hours, 168)  # 7 days default
    since = DateTime.add(DateTime.utc_now(), -window_hours * 3600, :second)

    Repo.all(
      from d in Routemind.Driver,
        join: s in Routemind.Stop, on: s.driver_id == d.id,
        join: r in Routemind.Route, on: s.route_id == r.id,
        left_join: eta in Routemind.EtaPrediction, on: eta.stop_id == s.id,
        where:
          d.fleet_id == ^fleet_id and
            s.status == :completed and
            s.completed_at >= ^since,
        group_by: [d.id, d.first_name, d.last_name],
        order_by: [
          desc:
            fragment(
              "COUNT(CASE WHEN ABS(EXTRACT(EPOCH FROM ? - ?) / 60) <= 5 THEN 1 END) * 100.0 / NULLIF(COUNT(?), 0)",
              s.completed_at,
              eta.eta_at,
              s.id
            )
        ],
        limit: ^limit,
        select: %{
          driver_id: d.id,
          first_name: d.first_name,
          last_name: d.last_name,
          stops_completed: count(s.id),
          on_time_rate:
            fragment(
              "ROUND(COUNT(CASE WHEN ABS(EXTRACT(EPOCH FROM ? - ?) / 60) <= 5 THEN 1 END) * 100.0 / NULLIF(COUNT(?), 0), 1)",
              s.completed_at,
              eta.eta_at,
              s.id
            )
        }
    )
  end

  # ── Heatmap data ──────────────────────────────────────────────────────────

  @doc """
  Return stop density data for the heatmap view.
  Clusters stops into ~500m grid cells for efficient rendering.
  """
  def stop_heatmap(fleet_id, opts \\ []) do
    since = DateTime.add(DateTime.utc_now(), -30 * 86_400, :second)
    grid_size = Keyword.get(opts, :grid_size, 0.005)  # ~500m in degrees

    Repo.all(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        where:
          r.fleet_id == ^fleet_id and
            s.status == :completed and
            s.completed_at >= ^since,
        group_by: [
          fragment("ROUND(ST_Y(?)::numeric / ?, 0) * ?", s.location, ^grid_size, ^grid_size),
          fragment("ROUND(ST_X(?)::numeric / ?, 0) * ?", s.location, ^grid_size, ^grid_size)
        ],
        select: %{
          lat: fragment("ROUND(ST_Y(?)::numeric / ?, 0) * ?", s.location, ^grid_size, ^grid_size),
          lng: fragment("ROUND(ST_X(?)::numeric / ?, 0) * ?", s.location, ^grid_size, ^grid_size),
          count: count(s.id)
        }
    )
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp count_routes(fleet_id, since, :any) do
    Repo.one(
      from r in Routemind.Route,
        where: r.fleet_id == ^fleet_id and r.inserted_at >= ^since,
        select: count(r.id)
    ) || 0
  end

  defp count_routes(fleet_id, since, status) do
    Repo.one(
      from r in Routemind.Route,
        where: r.fleet_id == ^fleet_id and r.status == ^status and r.updated_at >= ^since,
        select: count(r.id)
    ) || 0
  end

  defp count_stops(fleet_id, since, status) do
    Repo.one(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        where: r.fleet_id == ^fleet_id and s.status == ^status and s.completed_at >= ^since,
        select: count(s.id)
    ) || 0
  end

  defp avg_route_duration(fleet_id, since) do
    Repo.one(
      from r in Routemind.Route,
        where:
          r.fleet_id == ^fleet_id and
            r.status == :completed and
            r.completed_at >= ^since,
        select:
          fragment(
            "ROUND(AVG(EXTRACT(EPOCH FROM ? - ?)) / 60, 1)",
            r.completed_at,
            r.dispatched_at
          )
    )
  end

  defp on_time_rate(fleet_id, since) do
    result = Repo.one(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        join: eta in Routemind.EtaPrediction, on: eta.stop_id == s.id,
        where:
          r.fleet_id == ^fleet_id and
            s.status == :completed and
            s.completed_at >= ^since,
        select: %{
          on_time:
            fragment(
              "COUNT(CASE WHEN ABS(EXTRACT(EPOCH FROM ? - ?) / 60) <= 5 THEN 1 END)",
              s.completed_at,
              eta.eta_at
            ),
          total: count(s.id)
        }
    )

    case result do
      %{on_time: ot, total: t} when t > 0 -> Float.round(ot / t * 100, 1)
      _ -> nil
    end
  end

  defp count_active_vehicles(fleet_id) do
    Repo.one(
      from v in Routemind.Vehicle,
        where: v.fleet_id == ^fleet_id and v.status == :active,
        select: count(v.id)
    ) || 0
  end

  defp count_on_duty_drivers(fleet_id) do
    Repo.one(
      from d in Routemind.Driver,
        where: d.fleet_id == ^fleet_id and d.status == :on_duty,
        select: count(d.id)
    ) || 0
  end

  defp read_from_cache(fleet_id) do
    case Redix.command(:redix, ["GET", "kpis:#{fleet_id}"]) do
      {:ok, nil} -> :miss
      {:ok, json} -> {:ok, Jason.decode!(json, keys: :atoms)}
      _ -> :miss
    end
  end
end
