defmodule Routemind.MixProject do
  use Mix.Project

  def project do
    [
      app: :routemind,
      version: "0.1.0",
      elixir: "~> 1.16",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      test_coverage: [tool: ExCoveralls],
      preferred_cli_env: [
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.html": :test,
        "coveralls.github": :test
      ],
      dialyzer: [
        plt_add_apps: [:mix, :ex_unit],
        plt_file: {:no_warn, "priv/plts/dialyzer.plt"}
      ]
    ]
  end

  def application do
    [
      mod: {Routemind.Application, []},
      extra_applications: [:logger, :runtime_tools, :os_mon]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      # Phoenix framework
      {:phoenix, "~> 1.7.21"},           # 1.7.14 → 1.7.21 (security patches)
      {:phoenix_ecto, "~> 4.6"},
      {:ecto_sql, "~> 3.12"},
      {:postgrex, "~> 0.19"},
      {:phoenix_html, "~> 4.2"},          # 4.1 → 4.2
      {:phoenix_live_reload, "~> 1.5", only: :dev},
      {:phoenix_live_view, "~> 1.0"},
      {:floki, ">= 0.30.0", only: :test},
      {:phoenix_live_dashboard, "~> 0.8.6"},
      {:esbuild, "~> 0.9", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.2", runtime: Mix.env() == :dev},
      {:heroicons, "~> 0.5", runtime: false},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.1"},      # 1.0 → 1.1
      {:gettext, "~> 0.26"},
      {:jason, "~> 1.4"},
      {:dns_cluster, "~> 0.1.3"},         # 0.1.1 → 0.1.3
      {:bandit, "~> 1.6"},                # 1.5 → 1.6 (HTTP/2 security fix)

      # Geospatial
      {:geo_postgis, "~> 3.7"},
      {:geo, "~> 3.6"},

      # Authentication
      {:guardian, "~> 2.3"},
      {:guardian_db, "~> 3.0"},
      {:bcrypt_elixir, "~> 3.1"},

      # Job queue
      {:oban, "~> 2.19"},                 # 2.18 → 2.19 (Lifeline improvements)

      # Redis
      {:redix, "~> 1.5"},
      {:phoenix_pubsub_redis, "~> 3.0"},

      # HTTP client (for optimizer service)
      {:tesla, "~> 1.13"},                # 1.12 → 1.13
      {:hackney, "~> 1.20"},

      # Validation and changesets
      {:ecto_commons, "~> 0.3"},

      # Observability
      {:opentelemetry, "~> 1.5"},
      {:opentelemetry_api, "~> 1.4"},
      {:opentelemetry_phoenix, "~> 2.0"},
      {:opentelemetry_ecto, "~> 1.2"},
      {:prom_ex, "~> 1.9"},
      {:sentry, "~> 10.8"},               # 10.6 → 10.8 (better envelope support)

      # AWS (S3 for proof-of-delivery photos)
      {:ex_aws, "~> 2.5"},
      {:ex_aws_s3, "~> 2.5"},
      {:sweet_xml, "~> 0.7"},

      # Development tools
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:excoveralls, "~> 0.18", only: :test},
      {:ex_machina, "~> 2.8", only: :test},
      {:faker, "~> 0.18", only: [:dev, :test]},
      {:mox, "~> 1.2", only: :test}       # 1.1 → 1.2
    ]
  end

  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.build": ["tailwind routemind", "esbuild routemind"],
      "assets.deploy": [
        "tailwind routemind --minify",
        "esbuild routemind --minify",
        "phx.digest"
      ],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"]
    ]
  end
end
