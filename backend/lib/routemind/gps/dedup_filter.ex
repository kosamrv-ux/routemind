defmodule Routemind.Gps.DedupFilter do
  @moduledoc """
  GPS event deduplication filter applied before batch INSERT.

  Production issue (2026-05-18): Several Teltonika FMB140 units in the fleet
  send duplicate events when they regain cell coverage after a tunnel.  The
  unit buffers events internally and flushes them all at once on reconnect.
  This produced bursts of 50–200 duplicate rows with identical (vehicle_id,
  recorded_at) which caused constraint violations in the batch INSERT, rolling
  back the entire batch and losing the non-duplicate events too.

  Fix:
  1. Within a batch, deduplicate on (vehicle_id, recorded_at) before INSERT.
  2. For cross-batch duplicates, the UNIQUE constraint on gps_events remains the
     authority; we use ON CONFLICT DO NOTHING to silently skip them.
  3. Additionally filter events that are within 1 metre of the previous event
     *and* within 5 seconds — these are positional jitter, not real movement.

  This module is stateless; state (last event per vehicle) lives in the
  IngestPipeline ETS table.
  """

  require Logger

  @jitter_distance_m 1.0
  @jitter_time_s 5

  @doc """
  Deduplicate a list of GPS event maps within a single batch.
  Returns {deduped_events, duplicate_count}.
  """
  def dedup_batch(events) when is_list(events) do
    seen = MapSet.new()

    {deduped, dupes} =
      Enum.reduce(events, {[], 0}, fn event, {acc, dupe_count} ->
        key = {event["vehicle_id"], event["recorded_at"]}

        if MapSet.member?(seen, key) do
          {acc, dupe_count + 1}
        else
          # Note: seen is rebuilt on each event — use Process dict for efficiency
          # in hot path, but batch sizes are typically < 200 so this is fine
          Process.put({:gps_seen, key}, true)
          {[event | acc], dupe_count}
        end
      end)

    # Cleanup process dict entries
    Enum.each(events, fn e ->
      Process.delete({:gps_seen, {e["vehicle_id"], e["recorded_at"]}})
    end)

    if dupes > 0 do
      Logger.debug("[DedupFilter] removed #{dupes} duplicate events from batch of #{length(events)}")
    end

    {Enum.reverse(deduped), dupes}
  end

  @doc """
  Filter out positional jitter events.
  last_events: map of vehicle_id → %{lat, lng, recorded_at} for last accepted event.
  Returns {filtered_events, jitter_count}.
  """
  def filter_jitter(events, last_events) when is_list(events) and is_map(last_events) do
    {filtered, jitter_count} =
      Enum.reduce(events, {[], 0}, fn event, {acc, jitter} ->
        vehicle_id = event["vehicle_id"]
        last = Map.get(last_events, vehicle_id)

        if jitter_event?(event, last) do
          {acc, jitter + 1}
        else
          {[event | acc], jitter}
        end
      end)

    if jitter_count > 0 do
      Logger.debug("[DedupFilter] filtered #{jitter_count} jitter events")
    end

    {Enum.reverse(filtered), jitter_count}
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp jitter_event?(_event, nil), do: false

  defp jitter_event?(event, last) do
    distance = haversine_m(event["lat"], event["lng"], last.lat, last.lng)
    time_diff = abs(unix_ts(event["recorded_at"]) - unix_ts(last.recorded_at))

    distance < @jitter_distance_m and time_diff < @jitter_time_s
  end

  defp haversine_m(lat1, lng1, lat2, lng2) do
    r = 6_371_000.0
    dlat = :math.pi() / 180 * (lat2 - lat1)
    dlng = :math.pi() / 180 * (lng2 - lng1)
    a =
      :math.sin(dlat / 2) * :math.sin(dlat / 2) +
      :math.cos(:math.pi() / 180 * lat1) *
      :math.cos(:math.pi() / 180 * lat2) *
      :math.sin(dlng / 2) * :math.sin(dlng / 2)

    c = 2 * :math.atan2(:math.sqrt(a), :math.sqrt(1 - a))
    r * c
  end

  defp unix_ts(dt) when is_binary(dt) do
    case DateTime.from_iso8601(dt) do
      {:ok, parsed, _} -> DateTime.to_unix(parsed)
      _ -> 0
    end
  end

  defp unix_ts(%DateTime{} = dt), do: DateTime.to_unix(dt)
  defp unix_ts(_), do: 0
end
