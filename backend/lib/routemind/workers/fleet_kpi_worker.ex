defmodule Routemind.Workers.FleetKpiWorker do
  @moduledoc """
  Oban worker that aggregates fleet KPIs on a scheduled basis and caches
  results in Redis for fast retrieval by the analytics API.

  Scheduled at: every 15 minutes (configured in Application.ex via Oban crons).

  KPIs computed per fleet:
    - on_time_rate        — % of stops reached within +/- 5 min of ETA
    - avg_route_duration  — mean completed route duration in minutes
    - vehicle_utilization — % of active vehicles currently on a route
    - stops_per_hour      — fleet-wide throughput
    - idle_vehicle_count  — vehicles active but not on any route
    - failed_route_count  — routes in :failed state (rolling 24h)
    - avg_delay_min       — average stop delay vs. original ETA
  """

  use Oban.Worker, queue: :analytics, max_attempts: 3

  require Logger
  import Ecto.Query

  alias Routemind.Repo
  alias Routemind.Fleet.Fleet

  @redis_ttl_seconds 1_000  # ~16 min — slightly longer than scheduling interval
  @lookback_hours 24

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"fleet_id" => fleet_id}}) do
    Logger.info("[FleetKpiWorker] aggregating KPIs fleet=#{fleet_id}")

    kpis = %{
      on_time_rate: calc_on_time_rate(fleet_id),
      avg_route_duration_min: calc_avg_route_duration(fleet_id),
      vehicle_utilization: calc_vehicle_utilization(fleet_id),
      stops_per_hour: calc_stops_per_hour(fleet_id),
      idle_vehicle_count: calc_idle_vehicles(fleet_id),
      failed_route_count: calc_failed_routes(fleet_id),
      avg_delay_min: calc_avg_delay(fleet_id),
      computed_at: DateTime.utc_now() |> DateTime.to_iso8601()
    }

    cache_key = "kpis:#{fleet_id}"
    payload = Jason.encode!(kpis)

    case Redix.command(:redix, ["SET", cache_key, payload, "EX", @redis_ttl_seconds]) do
      {:ok, "OK"} ->
        Logger.debug("[FleetKpiWorker] cached KPIs for fleet=#{fleet_id}")
        :ok

      {:error, reason} ->
        Logger.warning("[FleetKpiWorker] Redis write failed: #{inspect(reason)}")
        # Return :ok so Oban doesn't retry just because Redis is slow
        :ok
    end
  end

  @impl Oban.Worker
  def perform(_job) do
    # Enqueue per-fleet jobs when called without args (e.g., from cron)
    Repo.all(from f in Fleet, select: f.id)
    |> Enum.each(fn fleet_id ->
      %{"fleet_id" => fleet_id}
      |> new()
      |> Oban.insert()
    end)

    :ok
  end

  # ── KPI calculations ──────────────────────────────────────────────────────

  defp since_dt, do: DateTime.add(DateTime.utc_now(), -@lookback_hours * 3600, :second)

  defp calc_on_time_rate(fleet_id) do
    # Count stops completed within 5-minute ETA window
    from(s in Routemind.Stop,
      join: r in Routemind.Route, on: s.route_id == r.id,
      join: eta in Routemind.EtaPrediction, on: eta.stop_id == s.id,
      where:
        r.fleet_id == ^fleet_id and
          s.status == :completed and
          s.completed_at >= ^since_dt(),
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
    |> Repo.one()
    |> case do
      %{on_time: ot, total: t} when t > 0 -> Float.round(ot / t * 100, 1)
      _ -> nil
    end
  end

  defp calc_avg_route_duration(fleet_id) do
    Repo.one(
      from r in Routemind.Route,
        where:
          r.fleet_id == ^fleet_id and
            r.status == :completed and
            r.completed_at >= ^since_dt(),
        select:
          fragment(
            "ROUND(AVG(EXTRACT(EPOCH FROM ? - ?) / 60), 1)",
            r.completed_at,
            r.dispatched_at
          )
    )
  end

  defp calc_vehicle_utilization(fleet_id) do
    total = Repo.one(
      from v in Routemind.Vehicle,
        where: v.fleet_id == ^fleet_id and v.status == :active,
        select: count(v.id)
    ) || 0

    active = Repo.one(
      from r in Routemind.Route,
        where:
          r.fleet_id == ^fleet_id and
            r.status in [:dispatched, :in_progress] and
            not is_nil(r.vehicle_id),
        select: count(r.vehicle_id, :distinct)
    ) || 0

    if total > 0, do: Float.round(active / total * 100, 1), else: 0.0
  end

  defp calc_stops_per_hour(fleet_id) do
    count = Repo.one(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        where:
          r.fleet_id == ^fleet_id and
            s.status == :completed and
            s.completed_at >= ^since_dt(),
        select: count(s.id)
    ) || 0

    Float.round(count / @lookback_hours, 2)
  end

  defp calc_idle_vehicles(fleet_id) do
    busy_ids = Repo.all(
      from r in Routemind.Route,
        where: r.fleet_id == ^fleet_id and r.status in [:dispatched, :in_progress],
        select: r.vehicle_id
    )

    Repo.one(
      from v in Routemind.Vehicle,
        where: v.fleet_id == ^fleet_id and v.status == :active and v.id not in ^busy_ids,
        select: count(v.id)
    ) || 0
  end

  defp calc_failed_routes(fleet_id) do
    Repo.one(
      from r in Routemind.Route,
        where:
          r.fleet_id == ^fleet_id and
            r.status == :failed and
            r.updated_at >= ^since_dt(),
        select: count(r.id)
    ) || 0
  end

  defp calc_avg_delay(fleet_id) do
    Repo.one(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        join: eta in Routemind.EtaPrediction, on: eta.stop_id == s.id,
        where:
          r.fleet_id == ^fleet_id and
            s.status == :completed and
            s.completed_at >= ^since_dt(),
        select:
          fragment(
            "ROUND(AVG(EXTRACT(EPOCH FROM ? - ?) / 60), 1)",
            s.completed_at,
            eta.eta_at
          )
    )
  end
end
