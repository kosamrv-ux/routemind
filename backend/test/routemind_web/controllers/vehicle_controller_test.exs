defmodule RoutemindWeb.VehicleControllerTest do
  use RoutemindWeb.ConnCase, async: true

  import Routemind.Factory

  setup %{conn: conn} do
    fleet = insert(:fleet)
    user = insert(:user, fleet: fleet, role: "dispatcher")
    conn = authenticated_conn(conn, user)
    %{conn: conn, fleet: fleet, user: user}
  end

  describe "GET /api/v1/vehicles" do
    test "returns paginated vehicle list for the fleet", %{conn: conn, fleet: fleet} do
      insert_list(3, :vehicle, fleet: fleet, status: "available")
      # Another fleet's vehicle — must not appear
      insert(:vehicle)

      response = get(conn, "/api/v1/vehicles") |> json_response(200)

      assert length(response["data"]) == 3
      assert response["meta"]["total_count"] == 3
    end

    test "filters by status", %{conn: conn, fleet: fleet} do
      insert(:vehicle, fleet: fleet, status: "available")
      insert(:vehicle, fleet: fleet, status: "on_route")

      response = get(conn, "/api/v1/vehicles?filter[status]=available") |> json_response(200)

      assert length(response["data"]) == 1
      assert hd(response["data"])["status"] == "available"
    end

    test "returns 401 without authentication" do
      conn = build_conn()
      get(conn, "/api/v1/vehicles") |> json_response(401)
    end
  end

  describe "GET /api/v1/vehicles/:id" do
    test "returns single vehicle", %{conn: conn, fleet: fleet} do
      vehicle = insert(:vehicle, fleet: fleet)

      response = get(conn, "/api/v1/vehicles/#{vehicle.id}") |> json_response(200)

      assert response["data"]["id"] == vehicle.id
      assert response["data"]["registration"] == vehicle.registration
    end

    test "returns 404 for another fleet's vehicle", %{conn: conn} do
      other_vehicle = insert(:vehicle)
      get(conn, "/api/v1/vehicles/#{other_vehicle.id}") |> json_response(404)
    end

    test "returns 404 for non-existent vehicle", %{conn: conn} do
      get(conn, "/api/v1/vehicles/00000000-0000-0000-0000-000000000000") |> json_response(404)
    end
  end

  describe "POST /api/v1/vehicles" do
    test "creates a vehicle with valid params", %{conn: conn, fleet: fleet} do
      params = %{
        "vehicle" => %{
          "registration" => "TEST-9999",
          "make" => "Mercedes",
          "model" => "Sprinter",
          "year" => 2024,
          "capacity_kg" => 1200.0,
          "fuel_type" => "diesel"
        }
      }

      response = post(conn, "/api/v1/vehicles", params) |> json_response(201)

      assert response["data"]["registration"] == "TEST-9999"
      assert response["data"]["fleet_id"] == fleet.id
    end

    test "returns 422 with missing required fields", %{conn: conn} do
      response = post(conn, "/api/v1/vehicles", %{"vehicle" => %{}}) |> json_response(422)
      assert Map.has_key?(response, "errors")
    end
  end

  describe "DELETE /api/v1/vehicles/:id" do
    test "retires an available vehicle", %{conn: conn, fleet: fleet} do
      vehicle = insert(:vehicle, fleet: fleet, status: "available")
      delete(conn, "/api/v1/vehicles/#{vehicle.id}") |> response(204)
    end

    test "returns 409 when vehicle is on an active route", %{conn: conn, fleet: fleet} do
      vehicle = insert(:vehicle, fleet: fleet, status: "on_route")
      response = delete(conn, "/api/v1/vehicles/#{vehicle.id}") |> json_response(409)
      assert response["errors"] |> hd() |> Map.get("code") == "VEHICLE_ON_ACTIVE_ROUTE"
    end
  end
end
