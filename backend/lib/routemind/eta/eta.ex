defmodule Routemind.ETA do
  @moduledoc """
  Context for ETA prediction computation and persistence.

  The ETA model (v1) is intentionally simple for the MVP:
    - Straight-line distance from current vehicle position to next stop
    - Speed estimate: speed reported in the most recent GPS event
    - Confidence interval: ±15% of estimated travel time
    - Cascade: subsequent stops add service_time + inter-stop travel

  This will be replaced with a proper model using OSRM road network
  distances and historical speed profiles in a future iteration.
  """

  import Ecto.Query, warn: false
  require Logger

  alias Routemind.Repo
  alias Routemind.ETA.Prediction
  alias Routemind.GPS.Event, as: GpsEvent

  @confidence_factor 0.15  # ±15% confidence interval

  @doc """
  Computes ETA predictions for remaining segments given the vehicle's current state.
  Returns a list of Prediction structs (not yet persisted).
  """
  def compute_predictions(vehicle_state, remaining_segments) do
    if Enum.empty?(remaining_segments) or is_nil(vehicle_state.last_position) do
      []
    else
      {_lng, lat} = extract_coords(vehicle_state.last_position)
      {_lng2, _lat2} = {nil, nil}  # unused but illustrative

      speed_kmh = safe_speed(vehicle_state.speed_kmh)
      base_time = DateTime.utc_now()

      {predictions, _} =
        Enum.reduce(remaining_segments, {[], base_time}, fn segment, {acc, current_eta} ->
          to_stop = segment.to_stop
          {stop_lng, stop_lat} = extract_coords(to_stop.location)

          vehicle_lat = if is_nil(lat), do: stop_lat, else: lat
          vehicle_lng_val = case vehicle_state.last_position do
            %Geo.Point{coordinates: {lng, _}} -> lng
            _ -> stop_lng
          end

          dist_km = haversine_km({vehicle_lat, vehicle_lng_val}, {stop_lat, stop_lng})
          travel_s = if speed_kmh > 0, do: (dist_km / speed_kmh) * 3600, else: 1800.0
          buffer_s = travel_s * @confidence_factor

          predicted_arrival = DateTime.add(current_eta, round(travel_s), :second)
          departure = DateTime.add(predicted_arrival, to_stop.service_time_s, :second)

          prediction = %Prediction{
            route_segment_id: segment.id,
            vehicle_id: vehicle_state.vehicle_id,
            stop_id: to_stop.id,
            predicted_arrival: predicted_arrival,
            confidence_low: DateTime.add(predicted_arrival, -round(buffer_s), :second),
            confidence_high: DateTime.add(predicted_arrival, round(buffer_s), :second),
            delay_minutes: compute_delay_minutes(segment.planned_arrival, predicted_arrival),
            model_version: "v1",
            trigger: "gps_update",
            predicted_at: DateTime.utc_now()
          }

          {[prediction | acc], departure}
        end)

      Enum.reverse(predictions)
    end
  end

  @doc "Persists a list of ETA predictions. Each prediction is a new row (immutable log)."
  def insert_predictions(predictions) do
    now = DateTime.utc_now()

    rows =
      Enum.map(predictions, fn p ->
        %{
          route_segment_id: p.route_segment_id,
          vehicle_id: p.vehicle_id,
          stop_id: p.stop_id,
          predicted_arrival: p.predicted_arrival,
          confidence_low: p.confidence_low,
          confidence_high: p.confidence_high,
          delay_minutes: p.delay_minutes,
          model_version: p.model_version,
          trigger: p.trigger,
          predicted_at: now
        }
      end)

    case Repo.insert_all("eta_predictions", rows, returning: [:id, :route_segment_id, :vehicle_id, :stop_id, :predicted_arrival, :delay_minutes, :confidence_low, :confidence_high]) do
      {_count, results} -> {:ok, results}
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────────

  defp extract_coords(%Geo.Point{coordinates: {lng, lat}}), do: {lng, lat}
  defp extract_coords(_), do: {-74.006, 40.7128}

  defp safe_speed(nil), do: 30.0
  defp safe_speed(speed) when is_float(speed) and speed > 5, do: speed
  defp safe_speed(%Decimal{} = d) do
    f = Decimal.to_float(d)
    if f > 5, do: f, else: 30.0
  end
  defp safe_speed(_), do: 30.0

  defp compute_delay_minutes(nil, _), do: 0
  defp compute_delay_minutes(planned, predicted) do
    diff_seconds = DateTime.diff(predicted, planned, :second)
    round(diff_seconds / 60)
  end

  defp haversine_km({lat1, lon1}, {lat2, lon2}) do
    import :math, only: [sin: 1, cos: 1, sqrt: 1, asin: 1, pi: 0]
    r = 6371.0
    dlat = (lat2 - lat1) * pi() / 180
    dlon = (lon2 - lon1) * pi() / 180
    lat1_r = lat1 * pi() / 180
    lat2_r = lat2 * pi() / 180
    a = sin(dlat / 2) ** 2 + cos(lat1_r) * cos(lat2_r) * sin(dlon / 2) ** 2
    r * 2 * asin(sqrt(a))
  end
end

defmodule Routemind.ETA.Prediction do
  @moduledoc "Ecto schema for eta_predictions table."

  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "eta_predictions" do
    field :predicted_arrival, :utc_datetime_usec
    field :confidence_low, :utc_datetime_usec
    field :confidence_high, :utc_datetime_usec
    field :delay_minutes, :integer, default: 0
    field :model_version, :string, default: "v1"
    field :trigger, :string
    field :predicted_at, :utc_datetime_usec

    belongs_to :route_segment, Routemind.Routes.RouteSegment
    belongs_to :vehicle, Routemind.Vehicles.Vehicle
    belongs_to :stop, Routemind.Stops.Stop
  end
end
