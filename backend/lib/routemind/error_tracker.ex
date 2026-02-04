defmodule Routemind.ErrorTracker do
  @moduledoc """
  Error tracking integration using Sentry.

  Provides context-enriched error capture with fleet, user, and request
  metadata attached to every Sentry event for easier triage.

  Configuration (set in runtime.exs):

      config :sentry,
        dsn: System.get_env("SENTRY_DSN"),
        environment_name: System.get_env("RELEASE_LEVEL", "development"),
        enable_source_code_context: true,
        root_source_code_paths: [File.cwd!()],
        tags: %{
          app: "routemind-backend",
          region: System.get_env("AWS_REGION", "us-east-1")
        },
        filter: Routemind.SentryFilter

  Usage:

      # Capture an exception with fleet context
      ErrorTracker.capture_exception(e, fleet_id: "xxx", user_id: "yyy")

      # Capture a message (non-exception)
      ErrorTracker.capture_message("Optimization timeout exceeded", level: :warning)
  """

  require Logger

  @doc "Capture an exception with optional context metadata."
  def capture_exception(exception, opts \\ []) do
    if sentry_enabled?() do
      Sentry.capture_exception(exception, build_opts(opts))
    else
      Logger.error("[ErrorTracker] #{Exception.format(:error, exception)}")
    end
  end

  @doc "Capture a plain message with optional context."
  def capture_message(message, opts \\ []) when is_binary(message) do
    if sentry_enabled?() do
      Sentry.capture_message(message, build_opts(opts))
    else
      level = Keyword.get(opts, :level, :error)
      Logger.log(level, "[ErrorTracker] #{message}")
    end
  end

  @doc "Set Sentry scope for the current process (use in long-running jobs)."
  def set_context(attrs) when is_map(attrs) do
    if sentry_enabled?() do
      Sentry.Context.set_extra_context(attrs)
    end

    :ok
  end

  @doc "Attach fleet and user context from a Plug.Conn (use in error plugs)."
  def set_conn_context(conn) do
    user = conn.assigns[:current_user]
    request_id = conn.assigns[:request_id]

    context = %{
      request_id: request_id,
      method: conn.method,
      path: conn.request_path,
      user_id: user && user.id,
      fleet_id: user && user.fleet_id,
      user_role: user && user.role
    }

    if sentry_enabled?() do
      Sentry.Context.set_request_context(%{
        url: "#{conn.scheme}://#{conn.host}#{conn.request_path}",
        method: conn.method,
        headers: %{"x-request-id" => request_id}
      })

      Sentry.Context.set_user_context(%{
        id: user && user.id,
        email: user && user.email
      })

      Sentry.Context.set_extra_context(context)
    end

    :ok
  end

  # ── Private ───────────────────────────────────────────────────────────────

  defp sentry_enabled? do
    Application.get_env(:sentry, :dsn) not in [nil, ""]
  end

  defp build_opts(opts) do
    extra =
      opts
      |> Keyword.take([:fleet_id, :user_id, :vehicle_id, :route_id, :request_id])
      |> Map.new()

    [
      level: Keyword.get(opts, :level, :error),
      extra: extra,
      tags: %{
        app: "routemind-backend",
        fleet_id: Keyword.get(opts, :fleet_id, "unknown")
      }
    ]
  end
end
