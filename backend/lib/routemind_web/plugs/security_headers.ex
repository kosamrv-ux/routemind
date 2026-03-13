defmodule RoutemindWeb.Plugs.SecurityHeaders do
  @moduledoc """
  Adds security response headers to all API responses.

  Headers applied:
    - Content-Security-Policy: API-only CSP (no scripts, no frames)
    - Strict-Transport-Security: HSTS with 1-year max-age, includeSubDomains
    - X-Content-Type-Options: nosniff (prevents MIME sniffing)
    - X-Frame-Options: DENY (clickjacking protection)
    - X-XSS-Protection: 0 (disabled — CSP supersedes XSS filter; disabled to
      avoid IE XSS filter bypass vulnerability)
    - Referrer-Policy: strict-origin-when-cross-origin
    - Permissions-Policy: deny geolocation, camera, microphone (API service)
    - Cache-Control: no-store for authenticated API responses
    - X-Request-ID: echo back the request ID from RequestId plug (correlation)

  CSP is intentionally strict for an API-only service. The frontend (Vite/React)
  has a separate CSP configured in nginx.conf — not via this plug.

  HSTS preload is NOT enabled by default. Submit to the preload list manually
  after confirming the domain is ready (irreversible).
  """

  import Plug.Conn

  @hsts_max_age 31_536_000  # 1 year in seconds

  def init(opts), do: opts

  def call(conn, _opts) do
    conn
    |> put_resp_header("content-security-policy", csp())
    |> put_resp_header("strict-transport-security", hsts())
    |> put_resp_header("x-content-type-options", "nosniff")
    |> put_resp_header("x-frame-options", "DENY")
    |> put_resp_header("x-xss-protection", "0")
    |> put_resp_header("referrer-policy", "strict-origin-when-cross-origin")
    |> put_resp_header("permissions-policy", permissions_policy())
    |> put_resp_header("cache-control", "no-store, max-age=0")
    |> put_resp_header("vary", "Origin, Accept-Encoding")
    |> echo_request_id()
  end

  # ── Private ───────────────────────────────────────────────────────────────

  defp csp do
    # API-only: deny everything except same-origin connections
    # (no scripts, fonts, images from external sources needed)
    "default-src 'none'; " <>
    "connect-src 'self'; " <>
    "frame-ancestors 'none'; " <>
    "form-action 'none'; " <>
    "base-uri 'none'"
  end

  defp hsts do
    "max-age=#{@hsts_max_age}; includeSubDomains"
  end

  defp permissions_policy do
    # Deny all powerful browser features — this is a JSON API, none are needed
    "camera=(), " <>
    "geolocation=(), " <>
    "microphone=(), " <>
    "payment=(), " <>
    "usb=(), " <>
    "interest-cohort=()"
  end

  defp echo_request_id(conn) do
    case conn.assigns[:request_id] do
      nil -> conn
      id -> put_resp_header(conn, "x-request-id", id)
    end
  end
end
