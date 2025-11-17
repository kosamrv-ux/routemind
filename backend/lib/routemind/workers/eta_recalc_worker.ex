defmodule Routemind.Workers.EtaRecalcWorker do
  @moduledoc """
  Oban job that recalculates ETAs for a vehicle that has deviated from its route.

  Triggered by VehicleProcess when off-route detection fires. The job:
    1. Loads the current route segment for the vehicle
    2. Computes updated travel time estimates using current speed and distance
    3. Inserts a new `eta_predictions` record for each remaining stop
    4. Broadcasts `eta_updated` events to the fleet channel

  ETA model (v1):
    - Remaining distance from current GPS position to next stop via straight-line
    - Speed estimate: rolling average of last 3 GPS readings
    - Dwell time buffer: service_time_s from stops table
    - Cascade: each subsequent stop's ETA = previous departure + travel_time
    - Confidence interval: ±15% of estimated travel time

  This is deliberately simple for the MVP. Future iterations will use:
    - OSRM for actual road network distances
    - Historical speed profiles by time-of-day and road type
    - Weather and traffic feed integration
  """

  use Oban.Worker, queue: :eta_recalc, max_attempts: 5, unique: [period: 60]

  alias Routemind.{Repo, Routes, ETA}
  alias Phoenix.PubSub

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"vehicle_id" => vehicle_id, "route_id" => route_id}}) do
    Logger.debug("ETA recalculation starting",
      vehicle_id: vehicle_id,
      route_id: route_id
    )

    with {:ok, vehicle} <- get_vehicle_state(vehicle_id),
         {:ok, remaining_segments} <- Routes.get_remaining_segments(route_id, vehicle_id),
         predictions <- ETA.compute_predictions(vehicle, remaining_segments),
         {:ok, saved} <- ETA.insert_predictions(predictions) do
      Enum.each(saved, &broadcast_eta_update(&1, vehicle.fleet_id))
      :ok
    else
      {:error, :vehicle_not_active} ->
        # Vehicle went idle between enqueue and execute — safe to discard
        {:cancel, "vehicle no longer active"}

      {:error, reason} ->
        Logger.error("ETA recalculation failed",
          vehicle_id: vehicle_id,
          route_id: route_id,
          reason: inspect(reason)
        )
        {:error, inspect(reason)}
    end
  end

  defp get_vehicle_state(vehicle_id) do
    case Routemind.Fleet.VehicleProcess.get_state(vehicle_id) do
      nil -> {:error, :vehicle_not_active}
      state -> {:ok, state}
    end
  end

  defp broadcast_eta_update(prediction, fleet_id) do
    PubSub.broadcast(
      Routemind.PubSub,
      "fleet:#{fleet_id}",
      {:eta_updated, %{
        route_segment_id: prediction.route_segment_id,
        vehicle_id: prediction.vehicle_id,
        stop_id: prediction.stop_id,
        predicted_arrival: prediction.predicted_arrival,
        delay_minutes: prediction.delay_minutes,
        confidence_low: prediction.confidence_low,
        confidence_high: prediction.confidence_high
      }}
    )
  end
end
