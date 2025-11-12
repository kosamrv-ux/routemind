defmodule Routemind.Application do
  @moduledoc """
  OTP Application entry point for RouteMind.

  Supervision tree:
    - Ecto Repo (database connection pool)
    - Phoenix PubSub (for fleet event broadcasting)
    - Oban (background job queue)
    - FleetSupervisor (VehicleProcess supervision tree)
    - Phoenix Endpoint
  """

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      # Database
      Routemind.Repo,

      # PubSub (adapter configured per env: PG2 for dev, Redis for prod)
      {Phoenix.PubSub, name: Routemind.PubSub},

      # Redis connection pool (for rate limiting, session cache)
      {Redix, {System.get_env("REDIS_URL") || "redis://localhost:6379", [name: :redix]}},

      # Oban job queue
      {Oban, Application.fetch_env!(:routemind, Oban)},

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
end
