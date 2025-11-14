defmodule Routemind.GPS do
  @moduledoc """
  Context module for GPS event processing.

  Handles parsing, validation, and bulk insertion of GPS events.
  Provides track query functions for historical replay.
  """

  import Ecto.Query, warn: false
  alias Routemind.Repo
  alias Routemind.GPS.Event

  @doc """
  Parses and validates a batch of raw GPS event maps from the ingest endpoint.
  Returns `{:ok, events}` or `{:error, {:invalid_events, errors}}`.
  """
  def parse_event_batch(vehicle_id, fleet_id, raw_events) do
    {valid, errors} =
      raw_events
      |> Enum.with_index()
      |> Enum.reduce({[], []}, fn {raw, idx}, {valid_acc, error_acc} ->
        case parse_single_event(vehicle_id, fleet_id, raw) do
          {:ok, event} -> {[event | valid_acc], error_acc}
          {:error, msg} -> {valid_acc, [{idx, msg} | error_acc]}
        end
      end)

    if Enum.empty?(errors) do
      {:ok, Enum.reverse(valid)}
    else
      {:error, {:invalid_events, Enum.reverse(errors)}}
    end
  end

  @doc """
  Bulk-inserts GPS events. Uses Repo.insert_all for efficiency —
  avoids N round trips to the database. Events are written to the
  partitioned `gps_events` table and routed to the correct partition
  automatically by PostgreSQL based on `recorded_at`.
  """
  def insert_events(events) when is_list(events) do
    now = DateTime.utc_now()

    rows =
      Enum.map(events, fn event ->
        %{
          vehicle_id: event.vehicle_id,
          fleet_id: event.fleet_id,
          position: event.position,
          altitude_m: event.altitude_m,
          speed_kmh: event.speed_kmh,
          heading_deg: event.heading_deg,
          accuracy_m: event.accuracy_m,
          hdop: event.hdop,
          satellite_count: event.satellite_count,
          recorded_at: event.recorded_at,
          received_at: now,
          raw_payload: event.raw_payload
        }
      end)

    case Repo.insert_all("gps_events", rows) do
      {count, _} when count > 0 -> :ok
      {0, _} -> {:error, :no_rows_inserted}
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp parse_single_event(vehicle_id, fleet_id, raw) do
    case {Map.get(raw, "lat"), Map.get(raw, "lng"), Map.get(raw, "recorded_at")} do
      {nil, _, _} -> {:error, "lat is required"}
      {_, nil, _} -> {:error, "lng is required"}
      {_, _, nil} -> {:error, "recorded_at is required"}

      {lat, lng, recorded_at_str} ->
        with {:ok, lat_f} <- parse_coord(lat, "lat"),
             {:ok, lng_f} <- parse_coord(lng, "lng"),
             {:ok, recorded_at, _} <- DateTime.from_iso8601(recorded_at_str) do
          event = %Event{
            vehicle_id: vehicle_id,
            fleet_id: fleet_id,
            position: Event.build_point(lat_f, lng_f),
            altitude_m: decimal_or_nil(raw["altitude_m"]),
            speed_kmh: decimal_or_nil(raw["speed_kmh"]),
            heading_deg: decimal_or_nil(raw["heading_deg"]),
            accuracy_m: decimal_or_nil(raw["accuracy_m"]),
            hdop: decimal_or_nil(raw["hdop"]),
            satellite_count: raw["satellite_count"],
            recorded_at: recorded_at,
            raw_payload: raw
          }
          {:ok, event}
        else
          {:error, reason} -> {:error, inspect(reason)}
        end
    end
  end

  defp parse_coord(value, _field) when is_float(value), do: {:ok, value}
  defp parse_coord(value, _field) when is_integer(value), do: {:ok, value * 1.0}
  defp parse_coord(value, field) when is_binary(value) do
    case Float.parse(value) do
      {f, ""} -> {:ok, f}
      _ -> {:error, "#{field} must be a numeric value"}
    end
  end
  defp parse_coord(_, field), do: {:error, "#{field} must be a number"}

  defp decimal_or_nil(nil), do: nil
  defp decimal_or_nil(value) when is_float(value), do: Decimal.from_float(value)
  defp decimal_or_nil(value) when is_integer(value), do: Decimal.new(value)
  defp decimal_or_nil(value) when is_binary(value) do
    case Decimal.parse(value) do
      {:ok, d} -> d
      _ -> nil
    end
  end
end
