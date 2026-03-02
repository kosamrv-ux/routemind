defmodule Routemind.Cache do
  @moduledoc """
  Redis-backed caching layer for expensive queries.

  Key design: all keys are namespaced by fleet_id to support multi-tenant
  cache invalidation. TTLs are tuned per domain:

    - Fleet summaries: 30 s (dashboard polls frequently)
    - Route lists: 60 s (changes on dispatch/optimization)
    - Vehicle positions: 5 s (near-realtime; GPS ingest invalidates on write)
    - Driver scorecards: 5 min (batch-computed every 2 min by EtaBatchWorker)
    - ETA calculations: 30 s (recalculated by EtaBatchWorker)
    - Analytics aggregates: 5 min (expensive PostGIS queries)

  All values are JSON-encoded with Jason.  The serialization is intentional —
  we never store structs so any caller can decode without loading beam modules.
  """

  require Logger
  alias Routemind.Cache.KeyBuilder

  @redix_pool :redix_pool

  # ── Public API ────────────────────────────────────────────────────────────────

  @doc "Fetch a cached value. Returns {:ok, value} or {:miss, nil}."
  def get(key) do
    case Redix.command(@redix_pool, ["GET", key]) do
      {:ok, nil} ->
        :telemetry.execute([:routemind, :cache, :miss], %{count: 1}, %{key: key})
        {:miss, nil}

      {:ok, json} ->
        :telemetry.execute([:routemind, :cache, :hit], %{count: 1}, %{key: key})
        {:ok, Jason.decode!(json)}

      {:error, reason} ->
        Logger.warning("Cache GET failed", key: key, reason: inspect(reason))
        {:miss, nil}
    end
  end

  @doc "Store a value with TTL in seconds. Returns :ok or :error."
  def put(key, value, ttl_s) do
    case Jason.encode(value) do
      {:ok, json} ->
        case Redix.command(@redix_pool, ["SET", key, json, "EX", ttl_s]) do
          {:ok, _} ->
            :telemetry.execute([:routemind, :cache, :put], %{count: 1}, %{key: key, ttl: ttl_s})
            :ok

          {:error, reason} ->
            Logger.warning("Cache SET failed", key: key, reason: inspect(reason))
            :error
        end

      {:error, reason} ->
        Logger.error("Cache encode failed", key: key, reason: inspect(reason))
        :error
    end
  end

  @doc "Fetch or compute a value. Calls fun/0 on miss and stores the result."
  def fetch(key, ttl_s, fun) do
    case get(key) do
      {:ok, cached} ->
        {:ok, cached}

      {:miss, _} ->
        result = fun.()
        put(key, result, ttl_s)
        {:ok, result}
    end
  end

  @doc "Delete a single key."
  def delete(key) do
    case Redix.command(@redix_pool, ["DEL", key]) do
      {:ok, _} -> :ok
      {:error, reason} ->
        Logger.warning("Cache DEL failed", key: key, reason: inspect(reason))
        :error
    end
  end

  @doc "Delete all keys matching a glob pattern (uses SCAN to avoid blocking)."
  def delete_pattern(pattern) do
    stream_scan(pattern, "0", 0)
  end

  @doc "Invalidate all cache entries scoped to a fleet."
  def invalidate_fleet(fleet_id) do
    delete_pattern(KeyBuilder.fleet_prefix(fleet_id) <> "*")
  end

  @doc "Invalidate route-related keys for a specific route."
  def invalidate_route(fleet_id, route_id) do
    delete_pattern(KeyBuilder.route_prefix(fleet_id, route_id) <> "*")
  end

  # ── SCAN-based deletion ───────────────────────────────────────────────────────

  defp stream_scan(pattern, cursor, deleted_count) do
    case Redix.command(@redix_pool, ["SCAN", cursor, "MATCH", pattern, "COUNT", "100"]) do
      {:ok, [next_cursor, keys]} ->
        if length(keys) > 0 do
          Redix.command(@redix_pool, ["DEL" | keys])
        end

        if next_cursor == "0" do
          {:ok, deleted_count + length(keys)}
        else
          stream_scan(pattern, next_cursor, deleted_count + length(keys))
        end

      {:error, reason} ->
        Logger.warning("Cache SCAN failed", pattern: pattern, reason: inspect(reason))
        {:error, reason}
    end
  end
end
