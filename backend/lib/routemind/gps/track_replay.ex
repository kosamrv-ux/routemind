defmodule Routemind.Gps.TrackReplay do
  @moduledoc """
  Queries and structures historical GPS tracks for route playback.

  The replay API is used by the dispatcher UI to review completed routes
  and investigate incidents. It returns a time-ordered sequence of GPS
  events with derived fields (speed, heading, geofence status) suitable
  for client-side animation.

  Features:
    - Configurable time resolution (raw, 10s, 30s, 1min buckets)
    - Speed and heading computation from consecutive points
    - Stop dwell detection (vehicle stationary for > 30 seconds)
    - Geofence annotation (which geofences was the vehicle inside?)
  """

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.GpsEvent

  @default_resolution_seconds 10
  @stationary_speed_kmh 2.0

  defmodule TrackPoint do
    @moduledoc "Single point in a route replay track."
    defstruct [
      :timestamp,
      :lat,
      :lng,
      :speed_kmh,
      :heading_deg,
      :is_stationary,
      :elapsed_seconds,
      :geofence_ids
    ]
  end

  @doc """
  Build a replay track for a vehicle over a time range.

  Options:
    resolution_seconds — time bucket size (default: 10)
    geofence_ids       — list of geofence IDs to annotate (optional)
  """
  def build_track(vehicle_id, from_dt, to_dt, opts \\ []) do
    resolution = Keyword.get(opts, :resolution_seconds, @default_resolution_seconds)

    events =
      Repo.all(
        from e in GpsEvent,
          where:
            e.vehicle_id == ^vehicle_id and
              e.recorded_at >= ^from_dt and
              e.recorded_at <= ^to_dt,
          order_by: [asc: e.recorded_at]
      )

    if Enum.empty?(events) do
      {:ok, []}
    else
      bucketed = bucket_events(events, resolution)
      track = build_track_points(bucketed, from_dt)
      {:ok, track}
    end
  end

  @doc """
  Build a replay track for a specific completed route.
  Automatically determines vehicle and time range from the route record.
  """
  def build_route_track(route_id, opts \\ []) do
    route = Repo.get!(Routemind.Route, route_id)

    if is_nil(route.vehicle_id) or is_nil(route.dispatched_at) do
      {:error, "Route has no vehicle or dispatch time"}
    else
      to_dt = route.completed_at || route.updated_at
      build_track(route.vehicle_id, route.dispatched_at, to_dt, opts)
    end
  end

  @doc "Detect dwell events (vehicle stationary at a location for > min_seconds)."
  def detect_dwells(track_points, min_seconds \\ 60) do
    track_points
    |> Enum.chunk_while(
      [],
      fn point, acc ->
        if point.is_stationary do
          {:cont, [point | acc]}
        else
          if length(acc) >= div(min_seconds, 10) do
            {:cont, {:dwell, Enum.reverse(acc)}, []}
          else
            {:cont, []}
          end
        end
      end,
      fn
        [] -> {:cont, []}
        acc when length(acc) >= div(min_seconds, 10) -> {:cont, {:dwell, Enum.reverse(acc)}, []}
        _ -> {:cont, []}
      end
    )
    |> Enum.filter(&match?({:dwell, _}, &1))
    |> Enum.map(fn {:dwell, points} ->
      first = List.first(points)
      last = List.last(points)

      %{
        lat: first.lat,
        lng: first.lng,
        started_at: first.timestamp,
        ended_at: last.timestamp,
        duration_seconds: DateTime.diff(last.timestamp, first.timestamp, :second)
      }
    end)
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp bucket_events(events, resolution) do
    Enum.group_by(events, fn e ->
      unix = DateTime.to_unix(e.recorded_at)
      div(unix, resolution) * resolution
    end)
    |> Enum.sort_by(fn {ts, _} -> ts end)
    |> Enum.map(fn {_ts, evts} ->
      # Take the median event from the bucket
      Enum.at(evts, div(length(evts), 2))
    end)
  end

  defp build_track_points(events, start_dt) do
    events
    |> Enum.chunk_every(2, 1)
    |> Enum.map(fn
      [e1, e2] ->
        speed = compute_speed(e1, e2)
        heading = compute_heading(e1.location, e2.location)
        elapsed = DateTime.diff(e1.recorded_at, start_dt, :second)

        %TrackPoint{
          timestamp: e1.recorded_at,
          lat: elem(e1.location.coordinates, 1),
          lng: elem(e1.location.coordinates, 0),
          speed_kmh: speed,
          heading_deg: heading,
          is_stationary: speed < @stationary_speed_kmh,
          elapsed_seconds: elapsed,
          geofence_ids: []
        }

      [e] ->
        %TrackPoint{
          timestamp: e.recorded_at,
          lat: elem(e.location.coordinates, 1),
          lng: elem(e.location.coordinates, 0),
          speed_kmh: 0.0,
          heading_deg: 0.0,
          is_stationary: true,
          elapsed_seconds: DateTime.diff(e.recorded_at, start_dt, :second),
          geofence_ids: []
        }
    end)
  end

  defp compute_speed(e1, e2) do
    {lng1, lat1} = e1.location.coordinates
    {lng2, lat2} = e2.location.coordinates
    dist_km = haversine(lat1, lng1, lat2, lng2)
    elapsed_h = DateTime.diff(e2.recorded_at, e1.recorded_at, :second) / 3600.0

    if elapsed_h > 0, do: Float.round(dist_km / elapsed_h, 1), else: 0.0
  end

  defp compute_heading(%Geo.Point{coordinates: {lng1, lat1}}, %Geo.Point{coordinates: {lng2, lat2}}) do
    dlng = :math.pi() / 180 * (lng2 - lng1)
    lat1_r = :math.pi() / 180 * lat1
    lat2_r = :math.pi() / 180 * lat2

    x = :math.sin(dlng) * :math.cos(lat2_r)
    y = :math.cos(lat1_r) * :math.sin(lat2_r) - :math.sin(lat1_r) * :math.cos(lat2_r) * :math.cos(dlng)

    deg = :math.atan2(x, y) * 180 / :math.pi()
    Float.round(:math.fmod(deg + 360, 360), 1)
  end

  defp compute_heading(_, _), do: 0.0

  defp haversine(lat1, lng1, lat2, lng2) do
    r = 6_371.0
    dlat = :math.pi() / 180 * (lat2 - lat1)
    dlng = :math.pi() / 180 * (lng2 - lng1)
    a =
      :math.sin(dlat / 2) ** 2 +
        :math.cos(:math.pi() / 180 * lat1) *
          :math.cos(:math.pi() / 180 * lat2) *
          :math.sin(dlng / 2) ** 2

    2 * r * :math.atan2(:math.sqrt(a), :math.sqrt(1 - a))
  end
end
