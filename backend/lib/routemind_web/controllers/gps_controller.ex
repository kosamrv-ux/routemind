defmodule RoutemindWeb.GpsController do
  @moduledoc """
  Handles GPS event ingestion from telematics devices.

  This endpoint accepts batched GPS events (up to 500 per request).
  Events are validated, bulk-inserted into `gps_events`, and then
  dispatched to the appropriate VehicleProcess for real-time state update.

  Authentication uses a device-scoped token (X-Device-Token header),
  NOT a user JWT. Device tokens are stored in Redis with their fleet_id.

  The response is always 202 Accepted — GPS ingest is fire-and-forward.
  We don't block on DB inserts or PubSub broadcasts.
  """

  use RoutemindWeb, :controller

  alias Routemind.GPS
  alias Routemind.Fleet.VehicleProcess

  require Logger

  @max_batch_size 500

  @doc """
  POST /api/v1/gps/events

  Body:
    {
      "vehicle_id": "uuid",
      "events": [
        {
          "lat": 40.7580,
          "lng": -73.9855,
          "speed_kmh": 45.2,
          "heading_deg": 187.3,
          "accuracy_m": 4.0,
          "recorded_at": "2025-11-15T14:32:00Z"
        }
      ]
    }
  """
  def ingest(conn, %{"vehicle_id" => vehicle_id, "events" => raw_events}) do
    fleet_id = conn.assigns.fleet_id

    with :ok <- validate_batch_size(raw_events),
         {:ok, events} <- GPS.parse_event_batch(vehicle_id, fleet_id, raw_events),
         :ok <- GPS.insert_events(events) do
      # Dispatch the most recent event to the VehicleProcess for live state update
      # We only dispatch the latest position to avoid redundant broadcasts
      latest = Enum.max_by(events, & &1.recorded_at, DateTime)
      VehicleProcess.handle_gps_event(vehicle_id, fleet_id, latest)

      Logger.debug("GPS batch ingested",
        vehicle_id: vehicle_id,
        fleet_id: fleet_id,
        event_count: length(events)
      )

      conn
      |> put_status(:accepted)
      |> json(%{
        status: "accepted",
        accepted_count: length(events),
        vehicle_id: vehicle_id
      })
    else
      {:error, :batch_too_large} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          errors: [%{
            code: "BATCH_TOO_LARGE",
            message: "Maximum #{@max_batch_size} events per request"
          }]
        })

      {:error, {:invalid_events, errors}} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          errors: Enum.map(errors, fn {idx, msg} ->
            %{code: "VALIDATION_ERROR", field: "events[#{idx}]", message: msg}
          end)
        })

      {:error, reason} ->
        Logger.error("GPS ingest failed", vehicle_id: vehicle_id, reason: inspect(reason))

        conn
        |> put_status(:internal_server_error)
        |> json(%{errors: [%{code: "INTERNAL_ERROR", message: "Failed to persist GPS events"}]})
    end
  end

  def ingest(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{errors: [%{code: "BAD_REQUEST", message: "vehicle_id and events are required"}]})
  end

  defp validate_batch_size(events) when length(events) <= @max_batch_size, do: :ok
  defp validate_batch_size(_), do: {:error, :batch_too_large}
end
