defmodule RoutemindWeb.Plugs.FleetScope do
  @moduledoc """
  Plug that validates fleet_id scoping for all authenticated API requests.

  Ensures that the fleet_id path parameter (or body parameter) matches the
  fleet_id embedded in the JWT claim. This prevents horizontal privilege
  escalation where a user with valid credentials for fleet A could access
  fleet B's resources by substituting the fleet_id in the URL.

  Behaviour:
    - Extracts fleet_id from conn.assigns[:fleet_id] (set by Guardian pipeline)
    - Extracts requested fleet_id from path params or body params
    - Returns 403 if they don't match (not 404 — to avoid leaking existence)
    - On match: puts :resolved_fleet_id in conn.assigns for downstream use

  Usage in router:
      pipe_through [:api, :authenticated, :fleet_scoped]

  Note: some endpoints (e.g., superadmin, multi-fleet reports) bypass this
  plug by adding to the :admin pipe which uses RequireRole instead.
  """

  import Plug.Conn
  require Logger
  alias Routemind.Auth.AuditLogger

  def init(opts), do: opts

  def call(conn, _opts) do
    jwt_fleet_id = conn.assigns[:fleet_id]
    requested_fleet_id = extract_fleet_id(conn)

    cond do
      is_nil(jwt_fleet_id) ->
        # No fleet in JWT — should not happen after auth pipeline, but guard anyway
        conn
        |> send_resp(401, ~s({"errors":[{"code":"UNAUTHORIZED","message":"Authentication required"}]}))
        |> halt()

      is_nil(requested_fleet_id) ->
        # No fleet_id in request — use JWT fleet_id (single-fleet endpoints)
        assign(conn, :resolved_fleet_id, jwt_fleet_id)

      jwt_fleet_id == requested_fleet_id ->
        assign(conn, :resolved_fleet_id, jwt_fleet_id)

      true ->
        # Fleet mismatch — log and reject
        user_id = get_in(conn.assigns, [:current_user, :id])
        ip = conn.remote_ip |> :inet.ntoa() |> to_string()

        Logger.warning("Fleet scope violation",
          user_id: user_id,
          jwt_fleet_id: jwt_fleet_id,
          requested_fleet_id: requested_fleet_id,
          path: conn.request_path
        )

        AuditLogger.log(:permission_denied, user_id,
          fleet_id: jwt_fleet_id,
          ip_address: ip,
          metadata: %{
            reason: "fleet_scope_violation",
            requested_fleet_id: requested_fleet_id,
            path: conn.request_path
          }
        )

        conn
        |> send_resp(403, ~s({"errors":[{"code":"FORBIDDEN","message":"Access denied"}]}))
        |> halt()
    end
  end

  defp extract_fleet_id(conn) do
    # Try path params first (e.g., /api/v1/fleets/:fleet_id/routes)
    conn.path_params["fleet_id"] ||
    # Then body params (e.g., POST with fleet_id in body)
    get_in(conn.body_params, ["fleet_id"]) ||
    # Then query params (for GET with explicit fleet_id)
    conn.query_params["fleet_id"]
  end
end
