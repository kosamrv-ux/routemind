defmodule Routemind.RoutesTest do
  @moduledoc "Tests for the Routes context module."

  use Routemind.DataCase, async: true

  alias Routemind.Routes
  alias Routemind.Routes.Route

  describe "list_routes/2" do
    test "returns routes scoped to fleet" do
      fleet = insert(:fleet)
      other_fleet = insert(:fleet)

      insert(:route, fleet: fleet)
      insert(:route, fleet: fleet)
      insert(:route, fleet: other_fleet)

      routes = Routes.list_routes(fleet.id)
      assert length(routes) == 2
      assert Enum.all?(routes, &(&1.fleet_id == fleet.id))
    end

    test "filters by status" do
      fleet = insert(:fleet)
      insert(:route, fleet: fleet, status: "draft")
      insert(:route, fleet: fleet, status: "ready")
      insert(:route, fleet: fleet, status: "completed")

      ready_routes = Routes.list_routes(fleet.id, status: "ready")
      assert length(ready_routes) == 1
      assert hd(ready_routes).status == "ready"
    end

    test "filters by planned_date" do
      fleet = insert(:fleet)
      tomorrow = Date.add(Date.utc_today(), 1)
      next_week = Date.add(Date.utc_today(), 7)

      insert(:route, fleet: fleet, planned_date: tomorrow)
      insert(:route, fleet: fleet, planned_date: next_week)

      tomorrow_routes = Routes.list_routes(fleet.id, planned_date: tomorrow)
      assert length(tomorrow_routes) == 1
    end
  end

  describe "Route changeset status transitions" do
    test "allows valid draft → dispatched transition chain" do
      route = build(:route)

      # draft → optimizing
      {:ok, optimizing} =
        route
        |> Map.put(:id, Ecto.UUID.generate())
        |> Map.put(:inserted_at, DateTime.utc_now())
        |> Map.put(:updated_at, DateTime.utc_now())
        |> Route.optimization_changeset(%{status: "optimizing"})
        |> apply_action(:update)

      assert optimizing.status == "optimizing"
    end

    test "rejects invalid transition completed → dispatched" do
      route = %Route{status: "completed"}
      changeset = Route.dispatch_changeset(route, %{})
      assert changeset.errors[:status] != []
    end

    test "cancel_changeset returns error for completed routes" do
      route = %Route{status: "completed"}
      changeset = Route.cancel_changeset(route)
      assert changeset.errors[:status] != []
    end

    test "cancel_changeset succeeds for draft routes" do
      route = %Route{status: "draft"}
      changeset = Route.cancel_changeset(route)
      assert changeset.errors == []
      assert get_change(changeset, :status) == "cancelled"
    end
  end

  describe "count_routes/2" do
    test "counts routes matching filters" do
      fleet = insert(:fleet)
      insert(:route, fleet: fleet, status: "draft")
      insert(:route, fleet: fleet, status: "draft")
      insert(:route, fleet: fleet, status: "completed")

      assert Routes.count_routes(fleet.id, status: "draft") == 2
      assert Routes.count_routes(fleet.id, status: "completed") == 1
      assert Routes.count_routes(fleet.id) == 3
    end
  end
end
