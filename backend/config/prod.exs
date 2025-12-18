import Config

# Production config — most secrets come from runtime.exs (System.get_env at boot).
# This file contains compile-time prod settings only.

config :routemind, RoutemindWeb.Endpoint,
  cache_static_manifest: "priv/static/cache_manifest.json",
  server: true

config :logger, level: :info

config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id, :fleet_id, :vehicle_id]

# Use Jason for JSON encoding
config :phoenix, :json_library, Jason

# Oban production queues — more workers for high throughput
config :routemind, Oban,
  repo: Routemind.Repo,
  queues: [
    default: 10,
    optimize: 5,
    eta_recalc: 20,
    webhooks: 10
  ],
  plugins: [
    {Oban.Plugins.Pruner, max_age: 7 * 24 * 60 * 60},
    {Oban.Plugins.Reindexer, schedule: "@weekly"},
    {Oban.Plugins.Stager, interval: 1_000}
  ]
