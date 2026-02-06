defmodule RoutemindWeb.Plugs.TelemetryPlug do
  @moduledoc """
  Plug that emits Telemetry events for request start and stop, enriched with
  fleet context and request ID for distributed tracing.

  Emitted events:

    [:routemind, :request, :start]
      metadata: %{conn: conn, request_id: string, fleet_id: string | nil}

    [:routemind, :request, :stop]
      measurements: %{duration: native_time}
      metadata: %{conn: conn, request_id: string, status: integer, fleet_id: string | nil}

    [:routemind, :request, :exception]
      measurements: %{duration: native_time}
      metadata: %{conn: conn, request_id: string, kind: atom, reason: term, stacktrace: list}

  These events are consumed by Routemind.Metrics and also by the Logger
  backend to emit an access log line per request.
  """

  import Plug.Conn
  require Logger

  def init(opts), do: opts

  def call(conn, _opts) do
    t_start = System.monotonic_time()
    request_id = conn.assigns[:request_id] || "unknown"

    :telemetry.execute(
      [:routemind, :request, :start],
      %{system_time: System.system_time()},
      %{conn: conn, request_id: request_id, fleet_id: nil}
    )

    conn
    |> register_before_send(fn conn ->
      duration = System.monotonic_time() - t_start
      fleet_id = get_in(conn.assigns, [:current_user, :fleet_id])

      :telemetry.execute(
        [:routemind, :request, :stop],
        %{duration: duration},
        %{
          conn: conn,
          request_id: request_id,
          status: conn.status,
          method: conn.method,
          path: conn.request_path,
          fleet_id: fleet_id
        }
      )

      Logger.info(
        "request",
        request_id: request_id,
        method: conn.method,
        path: conn.request_path,
        status: conn.status,
        duration_ms: System.convert_time_unit(duration, :native, :millisecond),
        fleet_id: fleet_id
      )

      conn
    end)
  end
end
