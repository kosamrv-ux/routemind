defmodule RoutemindWeb.Plugs.CORS do
  @moduledoc """
  Environment-aware CORS configuration for the Routemind API.

  Allowed origins differ by environment:

    development: http://localhost:5173 (Vite dev server)
                 http://localhost:4000 (Phoenix dev server — Swagger UI)

    staging:     https://app-staging.routemind.io
                 https://admin-staging.routemind.io

    production:  https://app.routemind.io
                 https://admin.routemind.io
                 https://partner.routemind.io  (partner white-label portals)

  Wildcard origins are never permitted. The allowed_origins list is loaded
  at application start from config so it can be environment-specific without
  runtime overhead.

  CORS policy:
    - GET, POST, PUT, PATCH, DELETE, OPTIONS allowed
    - Authorization, Content-Type, X-Request-ID, X-Device-Token headers exposed
    - Credentials allowed (for cookie-based auth flows)
    - Preflight cache: 1 hour (max_age: 3600)

  WebSocket connections use the Guardian token in the connection parameters
  and are not subject to CORS (handled by UserSocket.connect/3).
  """

  import Plug.Conn

  @allowed_methods ~w(GET POST PUT PATCH DELETE OPTIONS HEAD)
  @allowed_headers ~w(Authorization Content-Type Accept X-Request-ID X-Device-Token)
  @exposed_headers ~w(X-RateLimit-Limit X-RateLimit-Remaining X-RateLimit-Reset X-Request-ID)
  @max_age 3600

  def init(opts), do: opts

  def call(%{method: "OPTIONS"} = conn, _opts) do
    origin = get_req_header(conn, "origin") |> List.first()

    if allowed_origin?(origin) do
      conn
      |> put_cors_headers(origin)
      |> send_resp(204, "")
      |> halt()
    else
      conn
      |> send_resp(403, ~s({"errors":[{"code":"CORS_FORBIDDEN","message":"Origin not allowed"}]}))
      |> halt()
    end
  end

  def call(conn, _opts) do
    origin = get_req_header(conn, "origin") |> List.first()

    if is_nil(origin) or allowed_origin?(origin) do
      put_cors_headers(conn, origin)
    else
      conn
      |> send_resp(403, ~s({"errors":[{"code":"CORS_FORBIDDEN","message":"Origin not allowed"}]}))
      |> halt()
    end
  end

  # ── Private ───────────────────────────────────────────────────────────────

  defp allowed_origin?(nil), do: true  # non-browser clients (curl, mobile apps)
  defp allowed_origin?(origin) do
    Enum.member?(allowed_origins(), origin)
  end

  defp allowed_origins do
    Application.get_env(:routemind, :cors_allowed_origins, default_origins())
  end

  defp default_origins do
    case Application.get_env(:routemind, :env, :prod) do
      :dev ->
        [
          "http://localhost:5173",
          "http://localhost:4000"
        ]

      :test ->
        ["http://localhost:5173"]

      _ ->
        # Production/staging — must be set explicitly in runtime config
        System.get_env("CORS_ALLOWED_ORIGINS", "")
        |> String.split(",")
        |> Enum.map(&String.trim/1)
        |> Enum.reject(&(&1 == ""))
    end
  end

  defp put_cors_headers(conn, nil), do: conn
  defp put_cors_headers(conn, origin) do
    conn
    |> put_resp_header("access-control-allow-origin", origin)
    |> put_resp_header("access-control-allow-methods", Enum.join(@allowed_methods, ", "))
    |> put_resp_header("access-control-allow-headers", Enum.join(@allowed_headers, ", "))
    |> put_resp_header("access-control-expose-headers", Enum.join(@exposed_headers, ", "))
    |> put_resp_header("access-control-allow-credentials", "true")
    |> put_resp_header("access-control-max-age", to_string(@max_age))
    |> put_resp_header("vary", "Origin")
  end
end
