defmodule Routemind.Eta.EtaTest do
  use Routemind.DataCase, async: true

  import Routemind.Factory

  alias Routemind.Eta

  describe "compute_predictions/2" do
    test "returns a prediction for each stop after the vehicle's current position" do
      fleet = insert(:fleet)
      vehicle = insert(:vehicle, fleet: fleet)

      stops =
        Enum.map(1..4, fn i ->
          insert(:stop,
            fleet: fleet,
            # Place stops in a line heading north from NYC
            location: %Geo.Point{coordinates: {-74.006, 40.71 + i * 0.01}, srid: 4326}
          )
        end)

      route = insert(:route, fleet: fleet, vehicle: vehicle)

      # Insert route segments for each stop
      Enum.each(Enum.with_index(stops), fn {stop, idx} ->
        insert(:route_segment,
          route: route,
          to_stop: stop,
          sequence: idx + 1,
          status: "pending"
        )
      end)

      vehicle_position = %{lat: 40.7128, lng: -74.006}

      predictions = Eta.compute_predictions(route.id, vehicle_position)

      assert length(predictions) == 4
      assert Enum.all?(predictions, &(&1.predicted_arrival_at != nil))
    end

    test "confidence interval low is before high" do
      fleet = insert(:fleet)
      vehicle = insert(:vehicle, fleet: fleet)
      stop = insert(:stop, fleet: fleet,
        location: %Geo.Point{coordinates: {-74.006, 40.75}, srid: 4326})
      route = insert(:route, fleet: fleet, vehicle: vehicle)
      insert(:route_segment, route: route, to_stop: stop, sequence: 1, status: "pending")

      [pred] = Eta.compute_predictions(route.id, %{lat: 40.71, lng: -74.006})

      low = DateTime.from_iso8601(pred.confidence_interval_low) |> elem(1)
      high = DateTime.from_iso8601(pred.confidence_interval_high) |> elem(1)

      assert DateTime.compare(low, high) == :lt
    end

    test "returns empty list for completed route" do
      fleet = insert(:fleet)
      vehicle = insert(:vehicle, fleet: fleet)
      route = insert(:route, fleet: fleet, vehicle: vehicle, status: "completed")

      predictions = Eta.compute_predictions(route.id, %{lat: 40.71, lng: -74.006})

      assert predictions == []
    end
  end
end
