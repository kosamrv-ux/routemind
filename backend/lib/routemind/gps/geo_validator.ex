defmodule Routemind.GPS.GeoValidator do
  @moduledoc """
  Geographic event validation for GPS ingest pipeline.

  Validates GPS events before they enter the ingest batcher to prevent
  bad data from polluting route calculations and ETA estimates.

  Validation rules:
    1. Coordinate bounds: lat -90..90, lon -180..180 (basic sanity)
    2. Speed bounds: 0..250 km/h (0 = stationary, 250 = max legal highway speed +50%)
    3. Heading bounds: 0..359 degrees
    4. Temporal bounds: timestamp within 5 minutes of server time
       (rejects events from mis-configured device clocks)
    5. Jump detection: rejects events where the vehicle would need to travel
       faster than 300 km/h from its previous position (likely GPS glitch)

  Jump detection uses the Haversine formula for great-circle distance.
  The threshold (300 km/h) is conservative — well above any plausible vehicle
  speed — to avoid false positives on GPS cold-start positioning errors.

  Returns {:ok, event} or {:error, reason} for use in the ingest pipeline.
  Rejected events are logged with reason for debugging but not retried.
  """

  require Logger

  @max_speed_kmh 250
  @jump_threshold_kmh 300
  @timestamp_tolerance_s 300  # 5 minutes
  @earth_radius_km 6_371.0

  @doc "Validate a GPS event map. Returns {:ok, event} or {:error, reason}."
  def validate(event) do
    with :ok <- validate_coordinates(event),
         :ok <- validate_speed(event),
         :ok <- validate_heading(event),
         :ok <- validate_timestamp(event) do
      {:ok, event}
    end
  end

  @doc "Validate and check for GPS position jumps against previous position."
  def validate_with_previous(event, prev_event) do
    with {:ok, event} <- validate(event) do
      check_position_jump(event, prev_event)
    end
  end

  # ── Coordinate validation ─────────────────────────────────────────────────

  defp validate_coordinates(%{lat: lat, lon: lon})
       when is_number(lat) and is_number(lon)
       and lat >= -90.0 and lat <= 90.0
       and lon >= -180.0 and lon <= 180.0 do
    :ok
  end
  defp validate_coordinates(%{lat: lat}) when lat < -90.0 or lat > 90.0 do
    {:error, {:invalid_coordinate, :lat_out_of_range, lat}}
  end
  defp validate_coordinates(%{lon: lon}) when lon < -180.0 or lon > 180.0 do
    {:error, {:invalid_coordinate, :lon_out_of_range, lon}}
  end
  defp validate_coordinates(_) do
    {:error, {:invalid_coordinate, :missing_or_non_numeric}}
  end

  # ── Speed validation ──────────────────────────────────────────────────────

  defp validate_speed(%{speed_kmh: speed})
       when is_number(speed) and speed >= 0 and speed <= @max_speed_kmh do
    :ok
  end
  defp validate_speed(%{speed_kmh: speed}) when is_number(speed) and speed < 0 do
    {:error, {:invalid_speed, :negative, speed}}
  end
  defp validate_speed(%{speed_kmh: speed}) when is_number(speed) and speed > @max_speed_kmh do
    {:error, {:invalid_speed, :exceeds_max, speed}}
  end
  defp validate_speed(%{speed_kmh: _}), do: {:error, {:invalid_speed, :non_numeric}}
  defp validate_speed(_), do: :ok  # speed_kmh is optional

  # ── Heading validation ────────────────────────────────────────────────────

  defp validate_heading(%{heading_deg: heading})
       when is_number(heading) and heading >= 0 and heading <= 359 do
    :ok
  end
  defp validate_heading(%{heading_deg: heading}) when is_number(heading) do
    {:error, {:invalid_heading, :out_of_range, heading}}
  end
  defp validate_heading(_), do: :ok  # heading_deg is optional

  # ── Timestamp validation ──────────────────────────────────────────────────

  defp validate_timestamp(%{occurred_at: occurred_at}) when is_binary(occurred_at) do
    case DateTime.from_iso8601(occurred_at) do
      {:ok, dt, _} ->
        age_s = abs(DateTime.diff(DateTime.utc_now(), dt, :second))
        if age_s <= @timestamp_tolerance_s do
          :ok
        else
          {:error, {:invalid_timestamp, :too_old_or_future, age_s}}
        end

      {:error, _} ->
        {:error, {:invalid_timestamp, :unparseable, occurred_at}}
    end
  end
  defp validate_timestamp(%{occurred_at: %DateTime{} = dt}) do
    age_s = abs(DateTime.diff(DateTime.utc_now(), dt, :second))
    if age_s <= @timestamp_tolerance_s, do: :ok,
       else: {:error, {:invalid_timestamp, :too_old_or_future, age_s}}
  end
  defp validate_timestamp(_), do: {:error, {:invalid_timestamp, :missing}}

  # ── Jump detection ────────────────────────────────────────────────────────

  defp check_position_jump(event, nil), do: {:ok, event}
  defp check_position_jump(event, prev) do
    distance_km = haversine_km(prev.lat, prev.lon, event.lat, event.lon)
    time_s = abs(DateTime.diff(parse_dt(event.occurred_at), parse_dt(prev.occurred_at), :second))

    if time_s > 0 do
      implied_speed_kmh = distance_km / (time_s / 3600)

      if implied_speed_kmh > @jump_threshold_kmh do
        Logger.warning("GPS position jump detected",
          vehicle_id: event[:vehicle_id],
          distance_km: Float.round(distance_km, 2),
          implied_speed_kmh: Float.round(implied_speed_kmh, 1)
        )
        {:error, {:position_jump, implied_speed_kmh}}
      else
        {:ok, event}
      end
    else
      {:ok, event}
    end
  end

  defp haversine_km(lat1, lon1, lat2, lon2) do
    dlat = :math.pi() / 180 * (lat2 - lat1)
    dlon = :math.pi() / 180 * (lon2 - lon1)
    a = :math.sin(dlat / 2) ** 2 +
        :math.cos(:math.pi() / 180 * lat1) *
        :math.cos(:math.pi() / 180 * lat2) *
        :math.sin(dlon / 2) ** 2
    c = 2 * :math.atan2(:math.sqrt(a), :math.sqrt(1 - a))
    @earth_radius_km * c
  end

  defp parse_dt(%DateTime{} = dt), do: dt
  defp parse_dt(str) when is_binary(str) do
    {:ok, dt, _} = DateTime.from_iso8601(str)
    dt
  end
end
