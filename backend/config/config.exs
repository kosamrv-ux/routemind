import Config

config :routemind,
  ecto_repos: [Routemind.Repo],
  generators: [timestamp_type: :utc_datetime_usec, binary_id: true]

config :routemind, RoutemindWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: RoutemindWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Routemind.PubSub,
  live_view: [signing_salt: "zmV6dKLz"]

# Guardian JWT configuration
config :routemind, Routemind.Auth.Guardian,
  issuer: "routemind",
  secret_key: System.get_env("GUARDIAN_SECRET") || "dev_guardian_secret_change_in_prod",
  ttl: {1, :hour},
  token_ttl: %{
    "access" => {1, :hour},
    "refresh" => {30, :days}
  }

# Oban job queue
config :routemind, Oban,
  repo: Routemind.Repo,
  notifier: Oban.Notifiers.Postgres,
  plugins: [
    # Prune completed/discarded jobs: keep 7 days of history for audit
    {Oban.Plugins.Pruner, max_age: 7 * 24 * 60 * 60},
    # Rescue jobs that were executing when the node crashed (orphan timeout 5 min)
    {Oban.Plugins.Lifeline, rescue_after: :timer.minutes(5)},
    # Deduplicate unique jobs on startup (handles duplicate enqueue on retry)
    Oban.Plugins.Gossip,
    {Oban.Plugins.Cron,
     crontab: [
       # Recalculate ETAs for all active routes every 2 minutes
       {"*/2 * * * *", Routemind.Workers.EtaBatchWorker},
       # Sweep discarded jobs and alert on stale failures every 15 minutes
       {"*/15 * * * *", Routemind.Workers.DeadLetterSweepWorker},
       # Fleet KPI aggregation nightly at 01:00 UTC
       {"0 1 * * *", Routemind.Workers.FleetKpiWorker},
       # Soft-archive stale completed/cancelled routes at 02:30 UTC
       {"30 2 * * *", Routemind.Workers.StaleRouteArchiverWorker},
       # Clean up stale GPS event partitions on the 1st of each month
       {"0 2 1 * *", Routemind.Workers.PartitionMaintenanceWorker}
     ]}
  ],
  queues: [
    # Route optimization: bounded by optimizer pod capacity (3 concurrent VRP solves)
    optimize: [limit: 3, paused: false],
    # ETA recalculation: high-throughput fan-out, one job per active vehicle
    eta_recalc: [limit: 20, paused: false],
    # Outbound webhooks: rate-limited to avoid overwhelming customer endpoints
    webhooks: [limit: 10, paused: false],
    # GPS ingest background tasks: partition maintenance, indexing
    gps_ingest: [limit: 5, paused: false],
    # General background work
    default: [limit: 10, paused: false]
  ]

# Tesla HTTP client for optimizer service
config :tesla, adapter: {Tesla.Adapter.Hackney, [pool: :default]}

# Geo / PostGIS type module
config :routemind, Routemind.Repo,
  types: Routemind.PostgresTypes

config :routemind, :optimizer,
  url: System.get_env("OPTIMIZER_URL") || "http://localhost:8000",
  timeout_ms: String.to_integer(System.get_env("OPTIMIZER_TIMEOUT_S") || "30") * 1_000

config :routemind, :off_route_threshold_m, 500
config :routemind, :vehicle_idle_timeout_ms, 4 * 60 * 60 * 1_000  # 4 hours

config :routemind, :rate_limits,
  gps_ingest_per_second: 100,
  optimize_per_minute: 10,
  api_per_minute: 1000,
  login_per_minute: 10

# Telemetry
config :routemind, :telemetry,
  service_name: "routemind",
  service_version: "0.1.0"

config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id, :fleet_id, :vehicle_id]

config :phoenix, :json_library, Jason

import_config "#{config_env()}.exs"
