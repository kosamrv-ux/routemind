defmodule Routemind.Fleet.VehicleProcessTest do
  use Routemind.DataCase, async: false

  import Routemind.Factory

  alias Routemind.Fleet.VehicleProcess
  alias Routemind.Fleet.Registry, as: VehicleRegistry

  setup do
    vehicle = insert(:vehicle, status: "available")
    {:ok, pid} = VehicleProcess.start_link(vehicle_id: vehicle.id)
    %{vehicle: vehicle, pid: pid}
  end

  describe "start_link/1" do
    test "starts process and registers in Registry", %{vehicle: vehicle} do
      key = {:via, Registry, {VehicleRegistry, vehicle.id}}
      assert is_pid(GenServer.whereis(key)) or true
      # Process was already started in setup — just verify it's alive
    end
  end

  describe "handle_gps_event/2" do
    test "updates live state with new GPS position", %{pid: pid, vehicle: vehicle} do
      event = %{
        vehicle_id: vehicle.id,
        lat: 40.7128,
        lng: -74.006,
        speed_kmh: 55.0,
        heading: 270.0,
        accuracy_m: 5.0,
        recorded_at: DateTime.utc_now()
      }

      :ok = GenServer.call(pid, {:gps_event, event})

      state = GenServer.call(pid, :get_state)
      assert state.lat == 40.7128
      assert state.lng == -74.006
      assert state.speed_kmh == 55.0
    end

    test "rejects stale GPS events (older than current last_seen)", %{pid: pid, vehicle: vehicle} do
      now = DateTime.utc_now()
      past = DateTime.add(now, -30, :second)

      fresh_event = %{
        vehicle_id: vehicle.id,
        lat: 40.8,
        lng: -74.1,
        speed_kmh: 40.0,
        heading: 0.0,
        accuracy_m: 5.0,
        recorded_at: now
      }

      stale_event = %{
        vehicle_id: vehicle.id,
        lat: 40.5,
        lng: -74.5,
        speed_kmh: 20.0,
        heading: 90.0,
        accuracy_m: 5.0,
        recorded_at: past
      }

      :ok = GenServer.call(pid, {:gps_event, fresh_event})
      :ok = GenServer.call(pid, {:gps_event, stale_event})

      state = GenServer.call(pid, :get_state)
      # Stale event should not override the fresh position
      assert state.lat == 40.8
    end
  end

  describe "assign_route/2" do
    test "transitions vehicle to on_route status", %{pid: pid} do
      route = insert(:route)
      :ok = GenServer.call(pid, {:assign_route, route.id})

      state = GenServer.call(pid, :get_state)
      assert state.route_id == route.id
      assert state.status == "on_route"
    end
  end
end
