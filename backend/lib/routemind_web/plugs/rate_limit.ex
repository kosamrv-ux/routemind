defmodule RoutemindWeb.Plugs.RateLimit do
  @moduledoc """
  Sliding-window rate limiting via Redis for all Routemind API endpoints.

  Buckets and limits (all per 60-second window):
    - GPS ingest:    1 000 req/min per device token   (per-vehicle throughput)
    - Optimize:         10 req/min per fleet_id        (VRP solver capacity)
    - API (general):   300 req/min per authenticated user
    - Auth login:       10 req/min per IP address      (brute-force mitigation)
    - Auth login:        5 req/min per (IP + username)  (credential stuffing)

  Algorithm: atomic Lua INCR + EXPIRE (sliding fixed window, ±60 s accuracy).
  Uses the KeyBuilder namespace (rm:v1:rl:...) so rate-limit keys share the
  same Redis instance but are segregated from cache keys.

  Fail-open: if Redis is unavailable, requests pass through with a log warning.
  This prevents Redis outages from taking down the API, at the cost of losing
  rate limiting for the duration of the outage (acceptable per ADR-007 trade-off).

  Response headers (RFC 6585 / IETF draft):
    X-RateLimit-Limit:     configured limit for this bucket
    X-RateLimit-Remaining: requests left in current window
    X-RateLimit-Reset:     Unix epoch when the window resets
    Retry-After:           seconds to wait (on 429 only)
  """

  import Plug.Conn
  require Logger

  alias Routemind.Cache.KeyBuilder

  # Per-window limits (60-second sliding window)
  @limits %{
    gps:            1_000,
    optimize:          10,
    api:              300,
    auth_ip:           10,
    auth_credential:    5
  }
  @window_sec 60

  # Atomic Lua: INCR + set EXPIRE only on first request to avoid resetting window
  @lua_script """
  local key = KEYS[1]
  local limit = tonumber(ARGV[1])
  local window = tonumber(ARGV[2])
  local current = redis.call('INCR', key)
  if current == 1 then
    redis.call('EXPIRE', key, window)
  end
  local ttl = redis.call('TTL', key)
  return {current, ttl}
  """

  def init(opts), do: opts

  def call(conn, opts) do
    bucket_type = Keyword.get(opts, :bucket, :api)
    {key, limit} = resolve_bucket(conn, bucket_type)

    case check_rate(key, limit) do
      {:ok, count, ttl} ->
        remaining = max(limit - count, 0)
        reset_at = System.os_time(:second) + max(ttl, 0)

        conn
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", to_string(remaining))
        |> put_resp_header("x-ratelimit-reset", to_string(reset_at))

      {:error, :rate_exceeded, ttl} ->
        reset_at = System.os_time(:second) + max(ttl, 0)

        :telemetry.execute([:routemind, :rate_limit, :exceeded], %{count: 1}, %{bucket: bucket_type})

        conn
        |> put_resp_header("retry-after", to_string(max(ttl, 1)))
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", "0")
        |> put_resp_header("x-ratelimit-reset", to_string(reset_at))
        |> send_resp(429, Jason.encode!(%{
          errors: [%{
            code: "RATE_LIMITED",
            message: "Too many requests. Retry after #{max(ttl, 1)} seconds.",
            retry_after_s: max(ttl, 1)
          }]
        }))
        |> halt()
    end
  end

  # ── Bucket resolution ─────────────────────────────────────────────────────

  defp resolve_bucket(conn, :gps) do
    device_token = conn |> get_req_header("x-device-token") |> List.first("unknown")
    key = KeyBuilder.rate_limit_ip(device_token, "gps")
    {key, @limits.gps}
  end

  defp resolve_bucket(conn, :optimize) do
    fleet_id = conn.assigns[:fleet_id] || "anon"
    key = KeyBuilder.rate_limit_fleet(fleet_id, "optimize")
    {key, @limits.optimize}
  end

  defp resolve_bucket(conn, :api) do
    user_id = get_in(conn.assigns, [:current_user, :id]) || "anon"
    key = KeyBuilder.rate_limit_user(user_id, "api")
    {key, @limits.api}
  end

  defp resolve_bucket(conn, :auth_ip) do
    ip = conn.remote_ip |> :inet.ntoa() |> to_string()
    key = KeyBuilder.rate_limit_ip(ip, "auth")
    {key, @limits.auth_ip}
  end

  defp resolve_bucket(conn, :auth_credential) do
    ip = conn.remote_ip |> :inet.ntoa() |> to_string()
    # Use body params email as part of key to detect credential-stuffing
    email = get_in(conn.body_params, ["user", "email"]) || "unknown"
    key = KeyBuilder.rate_limit_ip("#{ip}:#{email}", "auth_cred")
    {key, @limits.auth_credential}
  end

  # ── Redis check ───────────────────────────────────────────────────────────

  defp check_rate(key, limit) do
    case Redix.command(:redix_pool, ["EVAL", @lua_script, 1, key, limit, @window_sec]) do
      {:ok, [count, ttl]} when count > limit ->
        {:error, :rate_exceeded, ttl}

      {:ok, [count, ttl]} ->
        {:ok, count, ttl}

      {:error, reason} ->
        Logger.warning("RateLimit: Redis unavailable, failing open",
          key: key,
          reason: inspect(reason)
        )
        {:ok, 0, @window_sec}
    end
  end
end
