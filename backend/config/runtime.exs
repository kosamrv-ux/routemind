import Config
import System, only: [fetch_env!: 1, get_env: 2]

if config_env() == :prod do
  database_url = fetch_env!("DATABASE_URL")

  config :routemind, Routemind.Repo,
    url: database_url,
    pool_size: String.to_integer(get_env("POOL_SIZE", "15")),
    ssl: true,
    ssl_opts: [verify: :verify_none],
    socket_options: [:inet6]

  secret_key_base = fetch_env!("SECRET_KEY_BASE")

  host = get_env("PHX_HOST", "api.routemind.io")
  port = String.to_integer(get_env("PORT", "4000"))

  config :routemind, RoutemindWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [ip: {0, 0, 0, 0, 0, 0, 0, 0}, port: port],
    secret_key_base: secret_key_base

  config :routemind, Routemind.Auth.Guardian,
    secret_key: fetch_env!("GUARDIAN_SECRET")

  config :routemind, Routemind.PubSub,
    name: Routemind.PubSub,
    adapter: Phoenix.PubSub.Redis,
    url: fetch_env!("REDIS_URL"),
    node_name: System.get_env("FLY_APP_NAME") || "routemind"

  config :routemind, :optimizer,
    url: get_env("OPTIMIZER_URL", "http://optimizer:8000"),
    timeout_ms: String.to_integer(get_env("OPTIMIZER_TIMEOUT_S", "30")) * 1_000

  config :routemind, :redix,
    url: fetch_env!("REDIS_URL")

  if System.get_env("SENTRY_DSN") do
    config :sentry,
      dsn: System.get_env("SENTRY_DSN"),
      environment_name: config_env(),
      release: System.get_env("GIT_SHA", "unknown")
  end
end
