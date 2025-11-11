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
    Oban.Plugins.Pruner,
    {Oban.Plugins.Cron,
     crontab: [
       # Recalculate ETAs for all active routes every 2 minutes
       {"*/2 * * * *", Routemind.Workers.EtaBatchWorker},
       # Clean up stale GPS event partitions on the 1st of each month
       {"0 2 1 * *", Routemind.Workers.PartitionMaintenanceWorker}
     ]}
  ],
  queues: [
    optimize: 3,
    eta_recalc: 10,
    webhooks: 5,
    default: 5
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
