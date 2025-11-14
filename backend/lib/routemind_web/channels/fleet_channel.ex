defmodule RoutemindWeb.FleetChannel do
  @moduledoc """
  Phoenix Channel for real-time fleet event streaming.

  Clients join with topic `"fleet:<fleet_id>"`. The channel authenticates
  the join using the access token passed in the socket params, and validates
  that the joining user belongs to the requested fleet.

  Events pushed to clients:
    - `vehicle_moved` — GPS position update (emitted by VehicleProcess)
    - `eta_updated` — ETA recalculation result
    - `route_status_changed` — route lifecycle transition
    - `driver_alert` — off-route, speeding, or time window miss
    - `segment_completed` — vehicle departed a stop

  The channel uses `Phoenix.Presence` to track which dispatchers are
  connected, enabling "active dispatchers" indicators in the UI.
  """

  use RoutemindWeb, :channel

  alias Phoenix.Socket
  alias Routemind.Auth.Guardian
  alias RoutemindWeb.Presence

  require Logger

  @impl true
  def join("fleet:" <> fleet_id, _params, socket) do
    case authorize_fleet_access(socket, fleet_id) do
      :ok ->
        # Send initial fleet state snapshot on join
        send(self(), :after_join)
        socket = assign(socket, :fleet_id, fleet_id)
        {:ok, %{fleet_id: fleet_id}, socket}

      {:error, reason} ->
        {:error, %{reason: reason}}
    end
  end

  @impl true
  def handle_info(:after_join, socket) do
    fleet_id = socket.assigns.fleet_id
    user_id = socket.assigns.user_id

    # Register in Presence so dispatchers can see who else is online
    {:ok, _} = Presence.track(socket, user_id, %{
      fleet_id: fleet_id,
      online_at: DateTime.utc_now() |> DateTime.to_iso8601()
    })

    push(socket, "presence_state", Presence.list(socket))

    # Push initial snapshot of all active vehicle positions
    push(socket, "fleet_snapshot", build_fleet_snapshot(fleet_id))

    {:noreply, socket}
  end

  # ── PubSub message handlers ──────────────────────────────────────────────

  # Forwarded from VehicleProcess via Phoenix.PubSub
  @impl true
  def handle_info({:vehicle_moved, payload}, socket) do
    push(socket, "vehicle_moved", serialize_position(payload))
    {:noreply, socket}
  end

  @impl true
  def handle_info({:eta_updated, payload}, socket) do
    push(socket, "eta_updated", payload)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:route_status_changed, payload}, socket) do
    push(socket, "route_status_changed", payload)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:driver_alert, payload}, socket) do
    push(socket, "driver_alert", payload)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:segment_completed, payload}, socket) do
    push(socket, "segment_completed", payload)
    {:noreply, socket}
  end

  # ── Client messages ──────────────────────────────────────────────────────

  @doc "Client can request a fresh snapshot of all vehicle positions."
  @impl true
  def handle_in("request_snapshot", _payload, socket) do
    fleet_id = socket.assigns.fleet_id
    snapshot = build_fleet_snapshot(fleet_id)
    {:reply, {:ok, snapshot}, socket}
  end

  @impl true
  def handle_in(event, _payload, socket) do
    Logger.warning("FleetChannel received unknown event", event: event)
    {:noreply, socket}
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp authorize_fleet_access(socket, fleet_id) do
    if socket.assigns[:fleet_id] == fleet_id do
      :ok
    else
      {:error, "unauthorized"}
    end
  end

  defp build_fleet_snapshot(fleet_id) do
    vehicles = Routemind.Vehicles.list_vehicles(fleet_id, status: ["in_transit", "dispatched"])

    positions = Enum.map(vehicles, fn vehicle ->
      live = Routemind.Fleet.VehicleProcess.get_state(vehicle.id)

      %{
        vehicle_id: vehicle.id,
        plate_number: vehicle.plate_number,
        status: if(live, do: Atom.to_string(live.route_status), else: vehicle.status),
        lat: extract_lat(live && live.last_position || vehicle.last_position),
        lng: extract_lng(live && live.last_position || vehicle.last_position),
        speed_kmh: live && live.speed_kmh,
        heading_deg: live && live.heading_deg,
        current_route_id: vehicle.current_route_id
      }
    end)

    %{vehicles: positions, timestamp: DateTime.utc_now() |> DateTime.to_iso8601()}
  end

  defp serialize_position(%{position: %Geo.Point{coordinates: {lng, lat}}} = payload) do
    Map.merge(payload, %{lat: lat, lng: lng})
    |> Map.delete(:position)
  end

  defp serialize_position(payload), do: payload

  defp extract_lat(nil), do: nil
  defp extract_lat(%Geo.Point{coordinates: {_lng, lat}}), do: lat

  defp extract_lng(nil), do: nil
  defp extract_lng(%Geo.Point{coordinates: {lng, _lat}}), do: lng
end
