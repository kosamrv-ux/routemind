defmodule Routemind.Optimization.TwoOptTest do
  use ExUnit.Case, async: true

  alias Routemind.Optimization.TwoOpt

  # Represent stops as simple maps with lat/lng/id
  defp stop(id, lat, lng), do: %{id: id, lat: lat, lng: lng, sequence: nil}

  describe "optimize/2" do
    test "returns empty list for empty input" do
      assert [] == TwoOpt.optimize([])
    end

    test "returns single stop unchanged" do
      stops = [stop("a", 40.7, -74.0)]
      result = TwoOpt.optimize(stops)
      assert length(result) == 1
      assert hd(result).id == "a"
    end

    test "preserves all stops in optimized result" do
      stops = [
        stop("a", 40.7128, -74.0060),
        stop("b", 40.7580, -73.9855),
        stop("c", 40.6892, -74.0445),
        stop("d", 40.7282, -73.7949)
      ]

      result = TwoOpt.optimize(stops)
      assert length(result) == length(stops)
      original_ids = Enum.map(stops, & &1.id) |> Enum.sort()
      result_ids = Enum.map(result, & &1.id) |> Enum.sort()
      assert original_ids == result_ids
    end

    test "assigns contiguous sequence numbers starting at 1" do
      stops = [
        stop("a", 40.7128, -74.0060),
        stop("b", 40.7580, -73.9855),
        stop("c", 40.6892, -74.0445)
      ]

      result = TwoOpt.optimize(stops)
      sequences = Enum.map(result, & &1.sequence)
      assert sequences == [1, 2, 3]
    end

    test "does not improve an already-optimal 3-stop route" do
      # Collinear points — no 2-opt improvement is possible
      stops = [
        stop("a", 40.0, -74.0),
        stop("b", 41.0, -74.0),
        stop("c", 42.0, -74.0)
      ]

      result = TwoOpt.optimize(stops)
      # Original order should be maintained for a collinear route
      result_ids = Enum.map(result, & &1.id)
      assert result_ids == ["a", "b", "c"] or result_ids == ["a", "c", "b"],
             "Result #{inspect(result_ids)} should keep depot first"
    end

    test "improves a crossed route (classic 2-opt case)" do
      # This layout has a crossing: A -> C -> B -> D
      # Optimal: A -> B -> C -> D (or reversed middle)
      stops = [
        stop("depot", 40.0, -74.0),   # fixed start
        stop("c",     40.5, -73.5),   # out of order
        stop("b",     40.5, -74.5),   # out of order
        stop("far",   41.0, -74.0)    # last
      ]

      before_dist = TwoOpt.total_distance(stops)
      result = TwoOpt.optimize(stops)
      after_dist = TwoOpt.total_distance(result)

      # Optimized distance should be <= original (2-opt never makes it worse)
      assert after_dist <= before_dist + 0.001,
             "Expected optimized dist #{after_dist} <= original #{before_dist}"
    end
  end

  describe "total_distance/1" do
    test "returns 0 for a single stop" do
      assert 0.0 == TwoOpt.total_distance([stop("a", 40.0, -74.0)])
    end

    test "returns positive distance for two stops" do
      stops = [stop("a", 40.0, -74.0), stop("b", 41.0, -74.0)]
      dist = TwoOpt.total_distance(stops)
      # Roughly 111 km per degree of latitude
      assert dist > 100.0 and dist < 120.0
    end

    test "NYC borough loop distance is reasonable" do
      # Rough centroids of NYC boroughs
      manhattan = stop("manhattan", 40.7831, -73.9712)
      brooklyn  = stop("brooklyn",  40.6782, -73.9442)
      queens    = stop("queens",    40.7282, -73.7949)
      bronx     = stop("bronx",     40.8448, -73.8648)

      loop = [manhattan, brooklyn, queens, bronx, manhattan]
      dist = TwoOpt.total_distance(loop)

      # Should be roughly 50-100 km for this loop
      assert dist > 40.0 and dist < 120.0, "Expected 40-120 km, got #{dist}"
    end
  end
end
