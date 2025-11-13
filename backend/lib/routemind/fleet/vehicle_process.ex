defmodule Routemind.Fleet.VehicleProcess do
  @moduledoc """
  GenServer holding the live state of a single active vehicle.

  One VehicleProcess is started per active vehicle (on first GPS event)
  and lives until the vehicle is idle for `@idle_timeout_ms` milliseconds.

  State is recoverable from the database on restart — GPS events are persisted
  before being dispatched here, so no data is lost if this process crashes.

  The VehicleProcess is the authoritative source for real-time vehicle state
  (position, speed, heading, route status). Controllers that need live data
  should call `get_state/1` rather than hitting the database.
  """

  use GenServer, restart: :transient
  require Logger

  alias Phoenix.PubSub
  alias Routemind.GPS.Event, as: GpsEvent

  @idle_timeout_ms Application.compile_env(:routemind, :vehicle_idle_timeout_ms, 4 * 60 * 60 * 1_000)
  @off_route_threshold_m Application.compile_env(:routemind, :off_route_threshold_m, 500)

  defstruct [
    :vehicle_id,
    :fleet_id,
    :last_position,
    :last_event_at,
    :speed_kmh,
    :heading_deg,
    :current_route_id,
    :next_stop_id,
    :next_stop_eta,
    route_status: :idle
  ]

  # ── Public API ───────────────────────────────────────────────────────────

  def start_link(init_arg) do
    vehicle_id = Keyword.fetch!(init_arg, :vehicle_id)
    GenServer.start_link(__MODULE__, init_arg, name: via(vehicle_id))
  end

  @doc "Returns the current live state of the vehicle, or nil if not active."
  def get_state(vehicle_id) do
    case Registry.lookup(Routemind.Fleet.Registry, vehicle_id) do
      [{pid, _}] -> GenServer.call(pid, :get_state)
      [] -> nil
    end
  end

  @doc "Dispatches a GPS event to the vehicle process for state update and broadcast."
  def handle_gps_event(vehicle_id, fleet_id, event_attrs) do
    # Ensure a process exists for this vehicle
    ensure_started(vehicle_id, fleet_id)
    GenServer.cast(via(vehicle_id), {:gps_event, event_attrs})
  end

  @doc "Assigns a route to the vehicle (called by dispatch logic)."
  def assign_route(vehicle_id, route_id, next_stop_id) do
    GenServer.call(via(vehicle_id), {:assign_route, route_id, next_stop_id})
  end

  @doc "Clears the vehicle's route assignment (called on route completion)."
  def clear_route(vehicle_id) do
    GenServer.cast(via(vehicle_id), :clear_route)
  end

  # ── GenServer callbacks ───────────────────────────────────────────────────

  @impl true
  def init(init_arg) do
    vehicle_id = Keyword.fetch!(init_arg, :vehicle_id)
    fleet_id = Keyword.fetch!(init_arg, :fleet_id)

    Logger.info("VehicleProcess started", vehicle_id: vehicle_id, fleet_id: fleet_id)

    state = %__MODULE__{
      vehicle_id: vehicle_id,
      fleet_id: fleet_id,
      last_event_at: DateTime.utc_now()
    }

    # Load last known state from DB on startup to recover from crashes
    state = restore_state(state)

    {:ok, state, @idle_timeout_ms}
  end

  @impl true
  def handle_call(:get_state, _from, state) do
    {:reply, Map.from_struct(state), state, @idle_timeout_ms}
  end

  @impl true
  def handle_call({:assign_route, route_id, next_stop_id}, _from, state) do
    new_state = %{state |
      current_route_id: route_id,
      next_stop_id: next_stop_id,
      route_status: :on_route
    }
    broadcast_state_change(new_state, :route_assigned)
    {:reply, :ok, new_state, @idle_timeout_ms}
  end

  @impl true
  def handle_cast({:gps_event, event_attrs}, state) do
    new_state = apply_gps_event(state, event_attrs)

    # Broadcast vehicle_moved to fleet channel subscribers
    broadcast_vehicle_moved(new_state)

    # If vehicle went off-route, enqueue ETA recalculation
    if route_status_changed_to_off_route?(state, new_state) do
      enqueue_eta_recalc(new_state)
    end

    {:noreply, new_state, @idle_timeout_ms}
  end

  @impl true
  def handle_cast(:clear_route, state) do
    new_state = %{state |
      current_route_id: nil,
      next_stop_id: nil,
      next_stop_eta: nil,
      route_status: :idle
    }
    {:noreply, new_state, @idle_timeout_ms}
  end

  @impl true
  def handle_info(:timeout, state) do
    Logger.info("VehicleProcess idle timeout, shutting down",
      vehicle_id: state.vehicle_id,
      idle_for_ms: @idle_timeout_ms
    )
    {:stop, :normal, state}
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp via(vehicle_id) do
    {:via, Registry, {Routemind.Fleet.Registry, vehicle_id}}
  end

  defp ensure_started(vehicle_id, fleet_id) do
    case Registry.lookup(Routemind.Fleet.Registry, vehicle_id) do
      [] ->
        DynamicSupervisor.start_child(
          Routemind.Fleet.VehicleSupervisor,
          {__MODULE__, vehicle_id: vehicle_id, fleet_id: fleet_id}
        )

      _ ->
        :already_started
    end
  end

  defp apply_gps_event(state, %{position: position, recorded_at: recorded_at} = event) do
    route_status = determine_route_status(state, position)

    %{state |
      last_position: position,
      last_event_at: recorded_at,
      speed_kmh: Map.get(event, :speed_kmh),
      heading_deg: Map.get(event, :heading_deg),
      route_status: route_status
    }
  end

  defp determine_route_status(%{current_route_id: nil}, _position), do: :idle
  defp determine_route_status(state, position) do
    # In a full implementation, this would query the route segment geometry
    # to compute distance from planned path. For now we use the stored threshold.
    distance_from_route = compute_distance_from_route(state, position)

    if distance_from_route > @off_route_threshold_m do
      :off_route
    else
      :on_route
    end
  end

  # Stub — in production this calls Routemind.Routes to get segment geometry
  # and uses PostGIS ST_Distance for accurate computation
  defp compute_distance_from_route(_state, _position), do: 0

  defp broadcast_vehicle_moved(state) do
    payload = %{
      vehicle_id: state.vehicle_id,
      position: state.last_position,
      speed_kmh: state.speed_kmh,
      heading_deg: state.heading_deg,
      route_status: state.route_status,
      timestamp: state.last_event_at
    }

    PubSub.broadcast(
      Routemind.PubSub,
      "fleet:#{state.fleet_id}",
      {:vehicle_moved, payload}
    )
  end

  defp broadcast_state_change(state, event_type) do
    PubSub.broadcast(
      Routemind.PubSub,
      "fleet:#{state.fleet_id}",
      {event_type, %{vehicle_id: state.vehicle_id}}
    )
  end

  defp route_status_changed_to_off_route?(old_state, new_state) do
    old_state.route_status != :off_route and new_state.route_status == :off_route
  end

  defp enqueue_eta_recalc(state) do
    %{vehicle_id: state.vehicle_id, route_id: state.current_route_id}
    |> Routemind.Workers.EtaRecalcWorker.new()
    |> Oban.insert()
  end

  defp restore_state(state) do
    # Attempt to load last known position from DB
    case Routemind.Vehicles.get_vehicle(state.fleet_id, state.vehicle_id) do
      {:ok, vehicle} ->
        %{state |
          last_position: vehicle.last_position,
          last_event_at: vehicle.last_gps_at,
          current_route_id: vehicle.current_route_id
        }

      _ ->
        state
    end
  end
end
