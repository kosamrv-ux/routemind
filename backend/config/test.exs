import Config

config :routemind, Routemind.Repo,
  username: "routemind",
  password: "routemind_test",
  hostname: "localhost",
  database: "routemind_test",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

config :routemind, RoutemindWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "ci_secret_key_base_must_be_64_chars_long_0000000000000000000000",
  server: false

config :routemind, Routemind.Auth.Guardian,
  secret_key: "test_guardian_secret_32_chars_min"

config :routemind, :optimizer,
  url: "http://localhost:8001",  # mocked in tests
  timeout_ms: 5_000

config :routemind, Oban, testing: :inline

config :logger, level: :warning

config :phoenix, :plug_init_mode, :runtime
