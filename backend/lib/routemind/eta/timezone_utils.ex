defmodule Routemind.Eta.TimezoneUtils do
  @moduledoc """
  Timezone-safe helpers for ETA calculations.

  Production bug (discovered 2026-05-10): ETA windows were computed in UTC
  then compared against customer-provided time-window constraints that were
  wall-clock local times without timezone info.  For fleets in UTC-6/UTC-7
  this caused 6-7 hour drift in optimization constraints, producing infeasible
  routes that the solver rejected.

  Fix: all time-window inputs are now normalized to UTC before being passed to
  the optimizer.  The response includes both UTC and local representations.
  """

  @doc """
  Normalize a datetime string or struct to UTC.
  Accepts:
  - ISO 8601 with offset: "2026-05-12T09:00:00-05:00"
  - ISO 8601 UTC: "2026-05-12T14:00:00Z"
  - NaiveDateTime (assumed to be in tz, requires explicit tz parameter)
  """
  def to_utc(dt_string, assumed_timezone \\ "UTC") when is_binary(dt_string) do
    case DateTime.from_iso8601(dt_string) do
      {:ok, dt, _offset} ->
        # Already has timezone info — convert to UTC
        {:ok, DateTime.shift_zone!(dt, "UTC")}

      {:error, :missing_offset} ->
        # Wall-clock time without timezone — apply assumed_timezone
        case NaiveDateTime.from_iso8601(dt_string) do
          {:ok, naive} ->
            case DateTime.from_naive(naive, assumed_timezone) do
              {:ok, dt} -> {:ok, DateTime.shift_zone!(dt, "UTC")}
              {:ambiguous, first, _} ->
                # DST ambiguity: prefer the earlier (pre-transition) interpretation
                {:ok, DateTime.shift_zone!(first, "UTC")}
              {:gap, _, second} ->
                # DST gap: use the post-transition time
                {:ok, DateTime.shift_zone!(second, "UTC")}
              {:error, _} ->
                {:error, :invalid_timezone}
            end
          {:error, _} ->
            {:error, :invalid_datetime}
        end

      {:error, _} ->
        {:error, :invalid_datetime}
    end
  end

  def to_utc(%DateTime{} = dt, _assumed_timezone) do
    {:ok, DateTime.shift_zone!(dt, "UTC")}
  end

  @doc "Format a UTC datetime in a given timezone for display."
  def format_local(dt_utc, timezone) do
    case DateTime.shift_zone(dt_utc, timezone) do
      {:ok, local_dt} ->
        {:ok, %{
          utc: DateTime.to_iso8601(dt_utc),
          local: DateTime.to_iso8601(local_dt),
          timezone: timezone,
          offset: format_offset(local_dt.utc_offset)
        }}
      {:error, _} ->
        {:error, :invalid_timezone}
    end
  end

  @doc """
  Normalize all time_windows in an optimization constraints map to UTC.
  Also validates that earliest < latest for each window.
  """
  def normalize_time_windows(constraints, assumed_timezone \\ "UTC") do
    case Map.get(constraints, "time_windows") do
      nil ->
        {:ok, constraints}

      windows ->
        windows
        |> Enum.with_index()
        |> Enum.reduce_while({:ok, []}, fn {win, idx}, {:ok, acc} ->
          with {:ok, earliest_utc} <- to_utc(win["earliest"], assumed_timezone),
               {:ok, latest_utc} <- to_utc(win["latest"], assumed_timezone),
               :ok <- validate_window(earliest_utc, latest_utc, idx) do
            normalized = Map.merge(win, %{
              "earliest" => DateTime.to_iso8601(earliest_utc),
              "latest" => DateTime.to_iso8601(latest_utc)
            })
            {:cont, {:ok, acc ++ [normalized]}}
          else
            {:error, reason} -> {:halt, {:error, {reason, idx}}}
          end
        end)
        |> case do
          {:ok, normalized_windows} ->
            {:ok, Map.put(constraints, "time_windows", normalized_windows)}
          {:error, _} = err ->
            err
        end
    end
  end

  defp validate_window(earliest, latest, idx) do
    if DateTime.compare(earliest, latest) == :lt do
      :ok
    else
      {:error, {:invalid_window, idx, "earliest must be before latest"}}
    end
  end

  defp format_offset(seconds) do
    sign = if seconds >= 0, do: "+", else: "-"
    abs_secs = abs(seconds)
    hours = div(abs_secs, 3600)
    minutes = div(rem(abs_secs, 3600), 60)
    "#{sign}#{String.pad_leading(to_string(hours), 2, "0")}:#{String.pad_leading(to_string(minutes), 2, "0")}"
  end
end
