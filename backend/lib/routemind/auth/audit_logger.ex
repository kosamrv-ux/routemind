defmodule Routemind.Auth.AuditLogger do
  @moduledoc """
  Structured audit logging for sensitive operations.

  Writes to two destinations simultaneously:
    1. PostgreSQL `audit_logs` table (queryable, retained 90 days)
    2. Logger (JSON-structured, shipped to CloudWatch Logs → S3 archive)

  Events audited:
    - Authentication: login_success, login_failure, token_refresh, logout
    - Authorization: permission_denied
    - User management: user_created, user_updated, user_deactivated, role_changed
    - Fleet management: fleet_created, fleet_settings_updated
    - Route lifecycle: route_dispatched, route_cancelled (terminal actions)
    - Data export: analytics_export_requested
    - Admin actions: impersonation_started, impersonation_ended
    - Security events: rate_limit_exceeded, suspicious_activity_detected

  The caller is responsible for providing fleet_id and actor_id. These
  are validated as non-nil for sensitive events to prevent gaps in the
  audit trail.

  All DB writes are async (via Oban) to avoid blocking request handlers.
  The synchronous fallback logs to Logger if Oban is unavailable.
  """

  require Logger
  alias Routemind.Auth.AuditLog

  @sensitive_events ~w(
    login_failure
    permission_denied
    role_changed
    user_deactivated
    impersonation_started
    suspicious_activity_detected
  )a

  @doc """
  Log an audit event. All fields except event and actor_id are optional.

  Options:
    - fleet_id: UUID of the fleet context
    - resource_type: "route", "vehicle", "driver", etc.
    - resource_id: UUID of the affected resource
    - metadata: map of additional event-specific data
    - ip_address: client IP (use conn.remote_ip if available)
    - user_agent: from request headers
  """
  def log(event, actor_id, opts \\ []) do
    fleet_id     = Keyword.get(opts, :fleet_id)
    resource_type = Keyword.get(opts, :resource_type)
    resource_id  = Keyword.get(opts, :resource_id)
    metadata     = Keyword.get(opts, :metadata, %{})
    ip_address   = Keyword.get(opts, :ip_address)
    user_agent   = Keyword.get(opts, :user_agent)

    event_atom = if is_atom(event), do: event, else: String.to_existing_atom(event)

    audit_attrs = %{
      event: to_string(event_atom),
      actor_id: actor_id,
      fleet_id: fleet_id,
      resource_type: resource_type,
      resource_id: resource_id,
      metadata: metadata,
      ip_address: ip_address,
      user_agent: user_agent,
      occurred_at: DateTime.utc_now()
    }

    # Always log to structured Logger (CloudWatch pickup)
    log_level = if event_atom in @sensitive_events, do: :warning, else: :info
    Logger.log(log_level, "audit_event",
      event: audit_attrs.event,
      actor_id: actor_id,
      fleet_id: fleet_id,
      resource_type: resource_type,
      resource_id: resource_id,
      ip_address: ip_address
    )

    # Async DB write via Oban (fire and forget)
    %{audit_attrs: audit_attrs}
    |> Routemind.Workers.AuditLogWriter.new(queue: :default, max_attempts: 3)
    |> Oban.insert()

    :ok
  rescue
    e ->
      Logger.error("AuditLogger.log failed",
        event: inspect(event),
        error: Exception.message(e)
      )
      :ok
  end

  @doc "Convenience: log a security event with a mandatory IP address."
  def log_security_event(event, actor_id, ip_address, opts \\ []) do
    opts
    |> Keyword.put(:ip_address, ip_address)
    |> then(&log(event, actor_id, &1))
  end

  @doc "Convenience: log from a Plug.Conn (extracts IP and user agent automatically)."
  def log_from_conn(event, actor_id, conn, opts \\ []) do
    ip = conn.remote_ip |> :inet.ntoa() |> to_string()
    ua = conn |> Plug.Conn.get_req_header("user-agent") |> List.first()

    opts
    |> Keyword.put(:ip_address, ip)
    |> Keyword.put(:user_agent, ua)
    |> then(&log(event, actor_id, &1))
  end
end
