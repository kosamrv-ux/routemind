defmodule Routemind.Application do
  @moduledoc """
  OTP Application entry point for RouteMind.

  Supervision tree:
    - Ecto Repo (database connection pool)
    - Phoenix PubSub (for fleet event broadcasting)
    - Oban (background job queue)
    - FleetSupervisor (VehicleProcess supervision tree)
    - Phoenix Endpoint

  Pool size tuning (2026-05-28):
  Initial defaults were Ecto pool=10, Oban concurrency=10.  After the
  50-org staging load test we saw DBConnection.ConnectionError at peak GPS burst
  and optimizer starvation.  See ADR-010 notes and application.ex inline comments.
  """

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      # Database — pool bumped 10→20 after staging load test (see moduledoc)
      {Routemind.Repo, pool_size: repo_pool_size()},

      # Task supervisor for fire-and-forget async work (API key touch, etc.)
      {Task.Supervisor, name: Routemind.TaskSupervisor},

      # PubSub (adapter configured per env: PG2 for dev, Redis for prod)
      {Phoenix.PubSub, name: Routemind.PubSub},

      # Redis connection pool (for rate limiting, cache, session)
      {Redix, {System.get_env("REDIS_URL") || "redis://localhost:6379",
               [name: :redix, pool_size: 10]}},

      # Oban job queue — per-queue concurrency tuned from profiling
      {Oban, oban_config()},

      # Fleet registry and vehicle process supervisor
      Routemind.Fleet.Registry,
      Routemind.Fleet.VehicleSupervisor,

      # Phoenix Endpoint (must be last — depends on all services above)
      RoutemindWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: Routemind.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    RoutemindWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp repo_pool_size do
    case System.get_env("ECTO_POOL_SIZE") do
      nil -> 20
      s ->
        case Integer.parse(s) do
          {n, ""} when n > 0 -> n
          _ -> 20
        end
    end
  end

  defp oban_config do
    base = Application.fetch_env!(:routemind, Oban)

    Keyword.merge(base, queues: [
      gps_ingest: 40,   # I/O-only, high throughput
      optimize: 3,       # CPU-bound Python; 3 concurrent avoids overload
      eta_recalc: 20,
      webhooks: 15,      # external HTTP with retries
      default: 10
    ])
  end
end
