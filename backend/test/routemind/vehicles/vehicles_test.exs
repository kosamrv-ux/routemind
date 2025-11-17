defmodule Routemind.VehiclesTest do
  @moduledoc """
  Tests for the Routemind.Vehicles context module.
  """

  use Routemind.DataCase, async: true

  alias Routemind.Vehicles
  alias Routemind.Vehicles.Vehicle

  describe "list_vehicles/2" do
    test "returns all vehicles for the given fleet" do
      fleet = insert(:fleet)
      other_fleet = insert(:fleet)

      insert(:vehicle, fleet: fleet)
      insert(:vehicle, fleet: fleet)
      insert(:vehicle, fleet: other_fleet)

      vehicles = Vehicles.list_vehicles(fleet.id)

      assert length(vehicles) == 2
      assert Enum.all?(vehicles, &(&1.fleet_id == fleet.id))
    end

    test "filters by status when provided" do
      fleet = insert(:fleet)
      insert(:vehicle, fleet: fleet, status: "available")
      insert(:vehicle, fleet: fleet, status: "in_transit")
      insert(:vehicle, fleet: fleet, status: "maintenance")

      available = Vehicles.list_vehicles(fleet.id, status: "available")
      assert length(available) == 1
      assert hd(available).status == "available"
    end

    test "filters by multiple statuses when provided as list" do
      fleet = insert(:fleet)
      insert(:vehicle, fleet: fleet, status: "available")
      insert(:vehicle, fleet: fleet, status: "in_transit")
      insert(:vehicle, fleet: fleet, status: "retired")

      active = Vehicles.list_vehicles(fleet.id, status: ["available", "in_transit"])
      assert length(active) == 2
    end

    test "returns empty list for fleet with no vehicles" do
      fleet = insert(:fleet)
      assert Vehicles.list_vehicles(fleet.id) == []
    end
  end

  describe "get_vehicle/2" do
    test "returns {:ok, vehicle} when vehicle belongs to fleet" do
      fleet = insert(:fleet)
      vehicle = insert(:vehicle, fleet: fleet)

      assert {:ok, found} = Vehicles.get_vehicle(fleet.id, vehicle.id)
      assert found.id == vehicle.id
    end

    test "returns {:error, :not_found} when vehicle belongs to different fleet" do
      fleet = insert(:fleet)
      other_fleet = insert(:fleet)
      vehicle = insert(:vehicle, fleet: other_fleet)

      assert {:error, :not_found} = Vehicles.get_vehicle(fleet.id, vehicle.id)
    end

    test "returns {:error, :not_found} for non-existent vehicle ID" do
      fleet = insert(:fleet)
      assert {:error, :not_found} = Vehicles.get_vehicle(fleet.id, Ecto.UUID.generate())
    end
  end

  describe "create_vehicle/2" do
    test "creates a vehicle with valid attributes" do
      fleet = insert(:fleet)

      attrs = %{
        "vehicle_type" => "van",
        "capacity_kg" => 1500,
        "plate_number" => "NY1234AB",
        "make" => "Mercedes",
        "model" => "Sprinter",
        "year" => 2023
      }

      assert {:ok, vehicle} = Vehicles.create_vehicle(fleet.id, attrs)
      assert vehicle.fleet_id == fleet.id
      assert vehicle.vehicle_type == "van"
      assert vehicle.status == "available"
    end

    test "rejects invalid vehicle_type" do
      fleet = insert(:fleet)

      attrs = %{"vehicle_type" => "hovercraft", "capacity_kg" => 1000}

      assert {:error, changeset} = Vehicles.create_vehicle(fleet.id, attrs)
      assert "is invalid" in errors_on(changeset).vehicle_type
    end

    test "rejects zero or negative capacity" do
      fleet = insert(:fleet)

      attrs = %{"vehicle_type" => "van", "capacity_kg" => -100}

      assert {:error, changeset} = Vehicles.create_vehicle(fleet.id, attrs)
      assert errors_on(changeset).capacity_kg != []
    end

    test "normalizes VIN to uppercase" do
      fleet = insert(:fleet)

      attrs = %{
        "vehicle_type" => "van",
        "capacity_kg" => 1500,
        "vin" => "1hgbh41jxmn109186"  # lowercase
      }

      assert {:ok, vehicle} = Vehicles.create_vehicle(fleet.id, attrs)
      assert vehicle.vin == "1HGBH41JXMN109186"
    end
  end

  describe "retire_vehicle/1" do
    test "retires an available vehicle" do
      fleet = insert(:fleet)
      vehicle = insert(:vehicle, fleet: fleet, status: "available", current_route_id: nil)

      assert {:ok, updated} = Vehicles.retire_vehicle(vehicle)
      assert updated.status == "retired"
    end

    test "returns error when vehicle is on an active route" do
      fleet = insert(:fleet)
      vehicle = insert(:vehicle, fleet: fleet, current_route_id: Ecto.UUID.generate())

      assert {:error, :vehicle_on_active_route} = Vehicles.retire_vehicle(vehicle)
    end
  end
end
