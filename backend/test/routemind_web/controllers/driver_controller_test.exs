defmodule RoutemindWeb.DriverControllerTest do
  use RoutemindWeb.ConnCase, async: true

  import Routemind.Factory

  setup %{conn: conn} do
    fleet = insert(:fleet)
    user = insert(:user, fleet: fleet, role: "dispatcher")
    conn = authenticated_conn(conn, user)
    %{conn: conn, fleet: fleet}
  end

  describe "GET /api/v1/drivers" do
    test "returns driver list for the fleet", %{conn: conn, fleet: fleet} do
      insert_list(3, :driver, fleet: fleet)
      insert(:driver)

      response = get(conn, "/api/v1/drivers") |> json_response(200)

      assert length(response["data"]) == 3
    end

    test "filters by status", %{conn: conn, fleet: fleet} do
      insert(:driver, fleet: fleet, status: "active")
      insert(:driver, fleet: fleet, status: "inactive")

      response = get(conn, "/api/v1/drivers?filter[status]=active") |> json_response(200)

      assert length(response["data"]) == 1
    end
  end

  describe "GET /api/v1/drivers/:id" do
    test "returns single driver", %{conn: conn, fleet: fleet} do
      driver = insert(:driver, fleet: fleet)

      response = get(conn, "/api/v1/drivers/#{driver.id}") |> json_response(200)

      assert response["data"]["id"] == driver.id
      assert response["data"]["fleet_id"] == fleet.id
    end

    test "cross-fleet isolation", %{conn: conn} do
      other_driver = insert(:driver)
      get(conn, "/api/v1/drivers/#{other_driver.id}") |> json_response(404)
    end
  end

  describe "POST /api/v1/drivers" do
    test "creates a driver with valid params", %{conn: conn, fleet: fleet} do
      params = %{
        "driver" => %{
          "first_name" => "Taras",
          "last_name" => "Kovalenko",
          "email" => "taras.kovalenko@example.com",
          "phone" => "+13125559999",
          "license_number" => "DL-TEST-12345",
          "license_class" => "CDL-A",
          "license_expiry" => "2028-06-01"
        }
      }

      response = post(conn, "/api/v1/drivers", params) |> json_response(201)

      assert response["data"]["email"] == "taras.kovalenko@example.com"
      assert response["data"]["fleet_id"] == fleet.id
    end

    test "returns 422 for duplicate email within fleet", %{conn: conn, fleet: fleet} do
      existing = insert(:driver, fleet: fleet)

      params = %{
        "driver" => %{
          "first_name" => "Duplicate",
          "last_name" => "User",
          "email" => existing.email,
          "phone" => "+13125550001",
          "license_number" => "DL-OTHER-99",
          "license_class" => "CDL-B",
          "license_expiry" => "2028-01-01"
        }
      }

      post(conn, "/api/v1/drivers", params) |> json_response(422)
    end
  end

  describe "POST /api/v1/drivers/:id/start_shift" do
    test "starts a shift for an active driver", %{conn: conn, fleet: fleet} do
      driver = insert(:driver, fleet: fleet, status: "active", on_shift: false)

      response = post(conn, "/api/v1/drivers/#{driver.id}/start_shift") |> json_response(200)

      assert response["data"]["on_shift"] == true
    end
  end

  describe "POST /api/v1/drivers/:id/end_shift" do
    test "ends an active shift", %{conn: conn, fleet: fleet} do
      driver = insert(:driver, fleet: fleet, status: "active", on_shift: true)

      response = post(conn, "/api/v1/drivers/#{driver.id}/end_shift") |> json_response(200)

      assert response["data"]["on_shift"] == false
    end
  end
end
