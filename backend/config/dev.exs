import Config

config :routemind, Routemind.Repo,
  username: "routemind",
  password: "routemind_dev",
  hostname: "localhost",
  database: "routemind_dev",
  stacktrace: true,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10

config :routemind, RoutemindWeb.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: 4000],
  check_origin: false,
  code_reloader: true,
  debug_errors: true,
  secret_key_base: "V+mPWCf3M3W+HY2qFkCL5bV8PvF9DW7JhDL2jSzfJ4DplJjI6Gq8zFVhaqPCuQE7",
  watchers: [
    esbuild: {Esbuild, :install_and_run, [:routemind, ~w(--sourcemap=inline --watch)]},
    tailwind: {Tailwind, :install_and_run, [:routemind, ~w(--watch)]}
  ]

config :routemind, RoutemindWeb.Endpoint,
  live_reload: [
    patterns: [
      ~r"priv/static/(?!uploads/).*(js|css|png|jpeg|jpg|gif|svg)$",
      ~r"priv/gettext/.*(po)$",
      ~r"lib/routemind_web/(controllers|live|components|router)/.*(ex|heex)$"
    ]
  ]

config :routemind, Routemind.PubSub,
  name: Routemind.PubSub,
  adapter: Phoenix.PubSub.PG2

config :logger, level: :debug

config :phoenix, :stacktrace_depth, 20
config :phoenix, :plug_init_mode, :runtime
config :phoenix_live_view, :debug_heex_annotations, true
