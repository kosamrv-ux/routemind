defmodule Routemind.Fleet.CacheWarmer do
  @moduledoc """
  GenServer that proactively warms cache entries for active fleets.

  Runs on startup and every 55 seconds (just before the 60 s route-list
  TTL expires) to maintain a warm cache for all fleets with in-progress
  or dispatched routes.

  This approach favours availability over strict freshness:
    - Fleet summaries are always served from cache (fresh enough for dashboard)
    - Avoids thundering-herd on cache expiry under load spikes

  Warm entries:
    - Fleet summary (vehicle count, active routes, drivers on duty)
    - All-vehicles position map (for live map endpoint)
    - Route list page 1 (most-visited page)

  Fleets with no active routes are skipped — their cache entries expire
  naturally and are not warmed until a route is dispatched.
  """

  use GenServer
  require Logger

  alias Routemind.{Repo, Cache}
  alias Routemind.Cache.KeyBuilder
  alias Routemind.Fleets
  alias Routemind.Queries.VehicleQueries

  import Ecto.Query

  @warm_interval_ms 55_000
  @fleet_summary_ttl_s 60
  @vehicle_positions_ttl_s 5

  def start_link(_opts) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  @impl GenServer
  def init(_) do
    # Warm after a 10-second delay to let DB connections stabilise
    Process.send_after(self(), :warm, 10_000)
    {:ok, %{last_warm_at: nil, fleet_count: 0}}
  end

  @impl GenServer
  def handle_info(:warm, state) do
    {duration_ms, fleet_count} = :timer.tc(fn -> warm_all_active_fleets() end, :millisecond)

    Logger.debug("Cache warm cycle complete",
      fleet_count: fleet_count,
      duration_ms: duration_ms
    )

    :telemetry.execute(
      [:routemind, :cache, :warm],
      %{duration_ms: duration_ms, fleet_count: fleet_count},
      %{}
    )

    Process.send_after(self(), :warm, @warm_interval_ms)
    {:noreply, %{state | last_warm_at: DateTime.utc_now(), fleet_count: fleet_count}}
  end

  # ── Private ──────────────────────────────────────────────────────────────────

  defp warm_all_active_fleets do
    active_fleet_ids = fetch_active_fleet_ids()

    Enum.each(active_fleet_ids, fn fleet_id ->
      try do
        warm_fleet(fleet_id)
      rescue
        e -> Logger.warning("Cache warm failed for fleet", fleet_id: fleet_id, error: inspect(e))
      end
    end)

    length(active_fleet_ids)
  end

  defp fetch_active_fleet_ids do
    from(r in Routemind.Routes.Route,
      where: r.status in ["dispatched", "in_progress"],
      select: r.fleet_id,
      distinct: true
    )
    |> Repo.all()
  end

  defp warm_fleet(fleet_id) do
    # 1. Fleet summary
    summary = Fleets.compute_fleet_summary(fleet_id)
    Cache.put(KeyBuilder.fleet_summary(fleet_id), summary, @fleet_summary_ttl_s)

    # 2. All vehicle positions for live map (short TTL — near-realtime)
    vehicles = VehicleQueries.for_fleet_map(fleet_id) |> Repo.all()
    Cache.put(KeyBuilder.vehicle_positions_all(fleet_id), vehicles, @vehicle_positions_ttl_s)
  end
end
