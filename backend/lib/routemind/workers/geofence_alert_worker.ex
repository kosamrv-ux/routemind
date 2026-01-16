defmodule Routemind.Workers.GeofenceAlertWorker do
  @moduledoc """
  Oban worker that processes geofence crossing events detected by the GPS
  ingest pipeline and dispatches alerts to:

    1. The fleet's WebSocket channel (real-time dispatcher notification)
    2. The webhook delivery queue (POST to registered fleet webhook URLs)
    3. The audit log (compliance record)

  Enqueued by: Routemind.Gps.process_batch/1 when a crossing is detected.

  Args:
    fleet_id     — scopes the broadcast channel
    vehicle_id   — the vehicle that crossed the boundary
    geofence_id  — the geofence that was crossed
    event_type   — "enter" or "exit"
    occurred_at  — ISO8601 timestamp of the GPS event
    lat / lng    — coordinates at crossing time
  """

  use Oban.Worker, queue: :alerts, max_attempts: 5

  require Logger
  import Ecto.Query

  alias Routemind.Repo
  alias Routemind.Geofences.Geofence

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    %{
      "fleet_id" => fleet_id,
      "vehicle_id" => vehicle_id,
      "geofence_id" => geofence_id,
      "event_type" => event_type,
      "occurred_at" => occurred_at,
      "lat" => lat,
      "lng" => lng
    } = args

    geofence = Repo.get!(Geofence, geofence_id)
    vehicle = Repo.get!(Routemind.Vehicle, vehicle_id)

    payload = build_payload(geofence, vehicle, event_type, occurred_at, lat, lng)

    # 1. Broadcast to fleet channel
    RoutemindWeb.Endpoint.broadcast("fleet:#{fleet_id}", "geofence_alert", payload)

    # 2. Enqueue webhook delivery
    %{
      "fleet_id" => fleet_id,
      "event" => "geofence.#{event_type}",
      "payload" => payload
    }
    |> Routemind.Workers.WebhookDeliveryWorker.new()
    |> Oban.insert()

    # 3. Audit log
    Routemind.Auth.AuditLog.record("geofence.#{event_type}",
      fleet_id: fleet_id,
      target_id: vehicle_id,
      metadata: %{
        geofence_id: geofence_id,
        geofence_name: geofence.name,
        lat: lat,
        lng: lng,
        occurred_at: occurred_at
      }
    )

    Logger.info(
      "[GeofenceAlertWorker] #{event_type} alert fleet=#{fleet_id} " <>
        "vehicle=#{vehicle_id} geofence=#{geofence.name}"
    )

    :ok
  end

  defp build_payload(geofence, vehicle, event_type, occurred_at, lat, lng) do
    %{
      event_type: event_type,
      occurred_at: occurred_at,
      geofence: %{
        id: geofence.id,
        name: geofence.name,
        trigger_mode: geofence.trigger_mode
      },
      vehicle: %{
        id: vehicle.id,
        license_plate: vehicle.license_plate,
        type: vehicle.type
      },
      location: %{lat: lat, lng: lng}
    }
  end
end
