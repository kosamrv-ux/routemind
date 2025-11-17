defmodule Routemind.GPSTest do
  @moduledoc """
  Tests for the Routemind.GPS context module.
  Covers event batch parsing and validation logic.
  """

  use Routemind.DataCase, async: true

  alias Routemind.GPS

  @vehicle_id Ecto.UUID.generate()
  @fleet_id Ecto.UUID.generate()

  describe "parse_event_batch/3" do
    test "parses valid batch of events" do
      raw_events = [
        %{
          "lat" => 40.7580,
          "lng" => -73.9855,
          "speed_kmh" => 42.5,
          "heading_deg" => 187.3,
          "accuracy_m" => 4.0,
          "recorded_at" => "2025-11-15T14:32:00Z"
        },
        %{
          "lat" => 40.7595,
          "lng" => -73.9840,
          "speed_kmh" => 38.0,
          "heading_deg" => 190.0,
          "accuracy_m" => 5.5,
          "recorded_at" => "2025-11-15T14:32:30Z"
        }
      ]

      assert {:ok, events} = GPS.parse_event_batch(@vehicle_id, @fleet_id, raw_events)
      assert length(events) == 2

      first = hd(events)
      assert first.vehicle_id == @vehicle_id
      assert first.fleet_id == @fleet_id
      assert %Geo.Point{coordinates: {lng, lat}, srid: 4326} = first.position
      assert_in_delta lat, 40.7580, 0.0001
      assert_in_delta lng, -73.9855, 0.0001
    end

    test "returns error for events with missing lat" do
      raw_events = [
        %{"lng" => -73.9855, "recorded_at" => "2025-11-15T14:32:00Z"}
      ]

      assert {:error, {:invalid_events, errors}} = GPS.parse_event_batch(@vehicle_id, @fleet_id, raw_events)
      assert length(errors) == 1
      {idx, msg} = hd(errors)
      assert idx == 0
      assert msg =~ "lat"
    end

    test "returns error for events with invalid datetime" do
      raw_events = [
        %{"lat" => 40.7580, "lng" => -73.9855, "recorded_at" => "not-a-date"}
      ]

      assert {:error, {:invalid_events, errors}} = GPS.parse_event_batch(@vehicle_id, @fleet_id, raw_events)
      assert length(errors) == 1
    end

    test "accepts string numeric values for coordinates" do
      raw_events = [
        %{
          "lat" => "40.7580",
          "lng" => "-73.9855",
          "recorded_at" => "2025-11-15T14:32:00Z"
        }
      ]

      assert {:ok, [event]} = GPS.parse_event_batch(@vehicle_id, @fleet_id, raw_events)
      assert %Geo.Point{} = event.position
    end

    test "collects all errors from invalid batch" do
      raw_events = [
        %{"lat" => 40.7580, "lng" => -73.9855, "recorded_at" => "2025-11-15T14:32:00Z"},  # valid
        %{"lng" => -73.9855, "recorded_at" => "2025-11-15T14:32:10Z"},  # missing lat
        %{"lat" => 40.7580, "recorded_at" => "2025-11-15T14:32:20Z"}   # missing lng
      ]

      assert {:error, {:invalid_events, errors}} = GPS.parse_event_batch(@vehicle_id, @fleet_id, raw_events)
      assert length(errors) == 2
      indexes = Enum.map(errors, fn {idx, _} -> idx end)
      assert 1 in indexes
      assert 2 in indexes
    end

    test "returns empty list for empty batch" do
      assert {:ok, []} = GPS.parse_event_batch(@vehicle_id, @fleet_id, [])
    end
  end
end
