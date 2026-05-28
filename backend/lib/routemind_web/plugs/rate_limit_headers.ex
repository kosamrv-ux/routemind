defmodule RoutemindWeb.Plugs.RateLimitHeaders do
  @moduledoc """
  Ensures rate limit response headers conform to draft-ietf-httpapi-ratelimit-headers-06.

  Bug (2026-05-25): our original RateLimit plug used the legacy `X-RateLimit-*`
  header names and returned `X-RateLimit-Reset` as a Unix timestamp.  Several
  enterprise API clients (specifically the customer's Go SDK and Postman
  collection) expected:
  - `RateLimit-Limit`    (no X- prefix per the new IETF draft)
  - `RateLimit-Remaining`
  - `RateLimit-Reset`    as seconds-until-reset (delta), not epoch timestamp
  - `Retry-After`        on 429 responses (RFC 6585)

  We now emit both forms for backward compatibility during a 90-day transition,
  then will drop the `X-` prefixed headers at the next breaking change window.
  """

  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    # Read values set by the upstream RateLimit plug
    limit = conn.assigns[:rate_limit_limit]
    remaining = conn.assigns[:rate_limit_remaining]
    reset_at = conn.assigns[:rate_limit_reset_at]  # unix timestamp

    if is_nil(limit) do
      conn
    else
      reset_delta = max(0, reset_at - System.system_time(:second))

      conn
      # New IETF draft headers
      |> put_resp_header("ratelimit-limit", to_string(limit))
      |> put_resp_header("ratelimit-remaining", to_string(remaining))
      |> put_resp_header("ratelimit-reset", to_string(reset_delta))
      # Legacy X- headers (deprecated, kept for 90-day transition)
      |> put_resp_header("x-ratelimit-limit", to_string(limit))
      |> put_resp_header("x-ratelimit-remaining", to_string(remaining))
      |> put_resp_header("x-ratelimit-reset", to_string(reset_at))
    end
  end

  @doc "Add Retry-After header on 429 responses."
  def put_retry_after(conn, reset_at) do
    delta = max(1, reset_at - System.system_time(:second))
    put_resp_header(conn, "retry-after", to_string(delta))
  end
end
