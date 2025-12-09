defmodule RoutemindWeb.RouteControllerTest do
  use RoutemindWeb.ConnCase, async: true

  import Routemind.Factory

  setup %{conn: conn} do
    fleet = insert(:fleet)
    user = insert(:user, fleet: fleet, role: "dispatcher")
    conn = authenticated_conn(conn, user)
    %{conn: conn, fleet: fleet}
  end

  describe "GET /api/v1/routes" do
    test "returns route list for the fleet", %{conn: conn, fleet: fleet} do
      insert_list(2, :route, fleet: fleet, status: "draft")
      insert(:route)  # another fleet

      response = get(conn, "/api/v1/routes") |> json_response(200)

      assert length(response["data"]) == 2
    end

    test "filters by status", %{conn: conn, fleet: fleet} do
      insert(:route, fleet: fleet, status: "draft")
      insert(:route, fleet: fleet, status: "dispatched")

      response = get(conn, "/api/v1/routes?filter[status]=draft") |> json_response(200)

      assert length(response["data"]) == 1
      assert hd(response["data"])["status"] == "draft"
    end
  end

  describe "GET /api/v1/routes/:id" do
    test "returns route with segments", %{conn: conn, fleet: fleet} do
      route = insert(:route, fleet: fleet)

      response = get(conn, "/api/v1/routes/#{route.id}") |> json_response(200)

      assert response["data"]["id"] == route.id
    end

    test "returns 404 for another fleet's route", %{conn: conn} do
      other_route = insert(:route)
      get(conn, "/api/v1/routes/#{other_route.id}") |> json_response(404)
    end
  end

  describe "POST /api/v1/routes/:id/optimize" do
    test "accepts optimization request and returns 202", %{conn: conn, fleet: fleet} do
      route = insert(:route, fleet: fleet, status: "draft")

      response = post(conn, "/api/v1/routes/#{route.id}/optimize") |> json_response(202)

      assert response["data"]["optimization_status"] == "queued"
      assert Map.has_key?(response["data"], "oban_job_id")
    end

    test "returns 404 for route not belonging to fleet", %{conn: conn} do
      route = insert(:route, status: "draft")
      post(conn, "/api/v1/routes/#{route.id}/optimize") |> json_response(404)
    end
  end

  describe "POST /api/v1/routes" do
    test "creates a draft route with valid params", %{conn: conn, fleet: fleet} do
      vehicle = insert(:vehicle, fleet: fleet)
      driver = insert(:driver, fleet: fleet)

      params = %{
        "route" => %{
          "name" => "Morning Run A",
          "vehicle_id" => vehicle.id,
          "driver_id" => driver.id,
          "scheduled_date" => "2025-12-10"
        }
      }

      response = post(conn, "/api/v1/routes", params) |> json_response(201)

      assert response["data"]["name"] == "Morning Run A"
      assert response["data"]["status"] == "draft"
    end
  end
end
