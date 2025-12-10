defmodule RoutemindWeb.GpsControllerTest do
  use RoutemindWeb.ConnCase, async: true

  import Routemind.Factory

  setup do
    fleet = insert(:fleet)
    vehicle = insert(:vehicle, fleet: fleet, status: "on_route")

    # Device token stored in Redis — in tests we stub the auth plug
    device_token = "test_device_token_#{vehicle.id}"

    conn =
      build_conn()
      |> put_req_header("x-device-token", device_token)
      |> put_req_header("content-type", "application/json")

    # Assign vehicle directly for testing (bypassing Redis lookup in unit tests)
    conn = assign(conn, :device_vehicle, vehicle)

    %{conn: conn, fleet: fleet, vehicle: vehicle}
  end

  describe "POST /api/v1/gps/events" do
    test "accepts a valid GPS batch", %{conn: conn, vehicle: vehicle} do
      now = DateTime.utc_now() |> DateTime.to_iso8601()

      params = %{
        "events" => [
          %{
            "vehicle_id" => vehicle.id,
            "lat" => 40.7128,
            "lng" => -74.006,
            "accuracy_m" => 5.0,
            "speed_kmh" => 45.2,
            "heading" => 180.0,
            "recorded_at" => now
          },
          %{
            "vehicle_id" => vehicle.id,
            "lat" => 40.7135,
            "lng" => -74.0065,
            "accuracy_m" => 4.5,
            "speed_kmh" => 43.8,
            "heading" => 178.5,
            "recorded_at" => now
          }
        ]
      }

      response = post(conn, "/api/v1/gps/events", params) |> json_response(202)

      assert response["data"]["accepted"] == 2
      assert response["data"]["rejected"] == 0
    end

    test "rejects batch exceeding 500 events", %{conn: conn, vehicle: vehicle} do
      now = DateTime.utc_now() |> DateTime.to_iso8601()

      events =
        Enum.map(1..501, fn _ ->
          %{
            "vehicle_id" => vehicle.id,
            "lat" => 40.7128,
            "lng" => -74.006,
            "recorded_at" => now
          }
        end)

      post(conn, "/api/v1/gps/events", %{"events" => events}) |> json_response(422)
    end

    test "reports partially invalid events", %{conn: conn, vehicle: vehicle} do
      now = DateTime.utc_now() |> DateTime.to_iso8601()

      params = %{
        "events" => [
          %{"vehicle_id" => vehicle.id, "lat" => 40.7128, "lng" => -74.006, "recorded_at" => now},
          %{"vehicle_id" => vehicle.id, "lat" => 999.0, "lng" => -74.006, "recorded_at" => now}
        ]
      }

      response = post(conn, "/api/v1/gps/events", params) |> json_response(202)

      assert response["data"]["accepted"] == 1
      assert response["data"]["rejected"] == 1
    end

    test "rejects empty event list", %{conn: conn} do
      post(conn, "/api/v1/gps/events", %{"events" => []}) |> json_response(422)
    end
  end
end
