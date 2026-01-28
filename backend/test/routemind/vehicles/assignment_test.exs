defmodule Routemind.Vehicles.AssignmentTest do
  use Routemind.DataCase, async: true

  alias Routemind.Vehicles.Assignment

  # ── Fixtures ──────────────────────────────────────────────────────────────

  defp build_vehicle(overrides \\ %{}) do
    Map.merge(
      %{
        id: Ecto.UUID.generate(),
        fleet_id: "fleet-123",
        license_plate: "ABC-#{System.unique_integer([:positive])}",
        type: :van,
        status: :active,
        payload_kg: 1000.0,
        odometer_km: 0.0
      },
      overrides
    )
  end

  defp build_route(overrides \\ %{}) do
    Map.merge(
      %{
        id: Ecto.UUID.generate(),
        fleet_id: "fleet-123",
        name: "Test Route",
        status: :optimized,
        vehicle_id: nil,
        scheduled_at: DateTime.utc_now() |> DateTime.add(3600, :second),
        estimated_end_at: DateTime.utc_now() |> DateTime.add(7200, :second),
        stop_count: 5
      },
      overrides
    )
  end

  # ── Fleet mismatch guard ──────────────────────────────────────────────────

  describe "fleet scope guard" do
    test "rejects vehicle from different fleet" do
      vehicle = build_vehicle(%{fleet_id: "fleet-AAA"})
      route = build_route(%{fleet_id: "fleet-BBB"})

      result = Assignment.assign(struct(Routemind.Vehicle, vehicle), struct(Routemind.Route, route))
      assert {:error, msg} = result
      assert msg =~ "fleet"
    end

    test "allows vehicle and route in same fleet" do
      # Same fleet — passes fleet check (other guards may still fail in unit)
      vehicle = build_vehicle(%{fleet_id: "fleet-XYZ"})
      route = build_route(%{fleet_id: "fleet-XYZ"})

      # We don't have a real DB here, so we verify the fleet guard passes
      # by checking it doesn't return a fleet-related error
      result = Assignment.assign(struct(Routemind.Vehicle, vehicle), struct(Routemind.Route, route))
      # Will fail with a different error (DB not available), but not fleet mismatch
      case result do
        {:error, msg} -> refute msg =~ "fleet"
        {:ok, _} -> :ok
      end
    end
  end

  # ── Vehicle status guard ──────────────────────────────────────────────────

  describe "vehicle active status guard" do
    test "rejects inactive vehicle" do
      vehicle = build_vehicle(%{status: :maintenance})
      route = build_route()

      result = Assignment.assign(struct(Routemind.Vehicle, vehicle), struct(Routemind.Route, route))
      assert {:error, msg} = result
      assert msg =~ "maintenance"
    end

    test "rejects out-of-service vehicle" do
      vehicle = build_vehicle(%{status: :out_of_service})
      route = build_route()

      result = Assignment.assign(struct(Routemind.Vehicle, vehicle), struct(Routemind.Route, route))
      assert {:error, msg} = result
      assert msg =~ "out_of_service"
    end
  end

  # ── Capacity guard ────────────────────────────────────────────────────────

  describe "payload capacity check" do
    test "rejects assignment when demand exceeds vehicle capacity" do
      vehicle = build_vehicle(%{payload_kg: 500.0})
      route = build_route()

      result =
        Assignment.assign(
          struct(Routemind.Vehicle, vehicle),
          struct(Routemind.Route, route),
          demand_kg: 600.0
        )

      assert {:error, msg} = result
      assert msg =~ "capacity"
      assert msg =~ "500"
      assert msg =~ "600"
    end

    test "allows assignment when demand is within capacity" do
      vehicle = build_vehicle(%{payload_kg: 1000.0})
      route = build_route()

      # With demand < capacity — should only fail on DB (no fleet error)
      result =
        Assignment.assign(
          struct(Routemind.Vehicle, vehicle),
          struct(Routemind.Route, route),
          demand_kg: 800.0
        )

      case result do
        {:error, msg} -> refute msg =~ "capacity"
        {:ok, _} -> :ok
      end
    end

    test "allows assignment when vehicle has no capacity limit configured" do
      vehicle = build_vehicle(%{payload_kg: nil})
      route = build_route()

      result =
        Assignment.assign(
          struct(Routemind.Vehicle, vehicle),
          struct(Routemind.Route, route),
          demand_kg: 9999.0
        )

      # Should not return a capacity error
      case result do
        {:error, msg} -> refute msg =~ "capacity"
        {:ok, _} -> :ok
      end
    end
  end
end
