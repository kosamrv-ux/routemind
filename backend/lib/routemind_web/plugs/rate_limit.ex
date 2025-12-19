defmodule RoutemindWeb.Plugs.RateLimit do
  @moduledoc """
  Token-bucket rate limiting via Redis for GPS ingest and optimization endpoints.

  Buckets are keyed by:
    - GPS ingest: device token (per-vehicle, 1 000 req/min)
    - Optimize: fleet_id (per-fleet, 10 req/min)
    - Auth login: IP address (20 req/min to slow brute-force)

  Uses a Lua script executed atomically in Redis for correctness under concurrency.
  Returns 429 with Retry-After header when limit is exceeded.
  """

  import Plug.Conn

  @gps_limit 1_000
  @optimize_limit 10
  @auth_limit 20
  @window_sec 60

  # Lua: INCR + EXPIRE if first request in window
  @lua_script """
  local key = KEYS[1]
  local limit = tonumber(ARGV[1])
  local window = tonumber(ARGV[2])
  local current = redis.call('INCR', key)
  if current == 1 then
    redis.call('EXPIRE', key, window)
  end
  return {current, redis.call('TTL', key)}
  """

  def init(opts), do: opts

  def call(conn, opts) do
    bucket_type = Keyword.get(opts, :bucket, :gps)
    {key, limit} = resolve_bucket(conn, bucket_type)

    case check_rate(key, limit) do
      {:ok, remaining, _reset_in} ->
        conn
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", to_string(remaining))

      {:error, reset_in} ->
        conn
        |> put_resp_header("retry-after", to_string(reset_in))
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", "0")
        |> send_resp(429, ~s({"errors":[{"code":"RATE_LIMITED","message":"Too many requests. Retry after #{reset_in}s."}]}))
        |> halt()
    end
  end

  defp resolve_bucket(conn, :gps) do
    key = "rl:gps:#{get_req_header(conn, "x-device-token") |> List.first("unknown")}"
    {key, @gps_limit}
  end

  defp resolve_bucket(conn, :optimize) do
    fleet_id = conn.assigns[:fleet_id] || "anon"
    {"rl:optimize:#{fleet_id}", @optimize_limit}
  end

  defp resolve_bucket(conn, :auth) do
    ip = conn.remote_ip |> :inet.ntoa() |> to_string()
    {"rl:auth:#{ip}", @auth_limit}
  end

  defp check_rate(key, limit) do
    case Redix.command(:redix, ["EVAL", @lua_script, 1, key, limit, @window_sec]) do
      {:ok, [count, ttl]} ->
        remaining = max(limit - count, 0)

        if count > limit do
          {:error, ttl}
        else
          {:ok, remaining, ttl}
        end

      {:error, _} ->
        # Redis unavailable — fail open (allow request, log warning)
        require Logger
        Logger.warning("RateLimit: Redis unavailable, allowing request for #{key}")
        {:ok, limit, @window_sec}
    end
  end
end
