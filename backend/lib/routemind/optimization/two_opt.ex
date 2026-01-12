defmodule Routemind.Optimization.TwoOpt do
  @moduledoc """
  2-opt local search algorithm for route improvement.

  Used as a fast, in-process post-processor after the OR-Tools VRP solve
  to eliminate crossing edges that occasionally appear in CVRPTW solutions
  when time-window constraints are relaxed.

  Also used directly for small routes (≤ 15 stops) where calling the
  Python optimizer service adds unnecessary latency.

  Complexity: O(n²) per iteration, typically 3–8 iterations to convergence.

  Reference: Croes, G.A. (1958). A method for solving traveling-salesman problems.
  """

  @max_iterations 50

  @doc """
  Improve a stop sequence using 2-opt swaps.

  `stops` is a list of maps with at least `:id`, `:lat`, `:lng` keys.
  Returns the (potentially reordered) list with sequence fields updated.

  First stop (depot) is fixed; last stop is also fixed if `fixed_end: true`.
  """
  def optimize(stops, opts \\ []) do
    fixed_end = Keyword.get(opts, :fixed_end, false)

    case stops do
      [] -> []
      [_] -> stops
      _ ->
        route = Enum.map(stops, & &1)
        improved = run_two_opt(route, fixed_end, @max_iterations)
        resequence(improved)
    end
  end

  @doc """
  Calculate the total distance of a stop sequence in km.
  Useful for comparing before/after optimization.
  """
  def total_distance(stops) do
    stops
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.reduce(0.0, fn [a, b], acc -> acc + haversine(a, b) end)
  end

  # ── Core 2-opt ────────────────────────────────────────────────────────────

  defp run_two_opt(route, fixed_end, max_iter) do
    n = length(route)
    # Indices of mutable segment (exclude first depot; exclude last if fixed)
    start_i = 1
    end_i = if fixed_end, do: n - 2, else: n - 1

    Enum.reduce_while(1..max_iter, route, fn _iter, current ->
      {improved, next_route} = sweep(current, start_i, end_i)

      if improved do
        {:cont, next_route}
      else
        {:halt, current}
      end
    end)
  end

  defp sweep(route, start_i, end_i) do
    route_arr = List.to_tuple(route)
    n = tuple_size(route_arr)

    result =
      for i <- start_i..(end_i - 1),
          j <- (i + 1)..end_i,
          reduce: {false, route} do
        {improved, _best} = state ->
          # Current segment endpoints
          a = elem(route_arr, i - 1)
          b = elem(route_arr, i)
          c = elem(route_arr, j)
          d = elem(route_arr, min(j + 1, n - 1))

          # Cost before swap: d(a,b) + d(c,d)
          # Cost after swap:  d(a,c) + d(b,d)
          delta =
            haversine(a, c) + haversine(b, d) -
              (haversine(a, b) + haversine(c, d))

          if delta < -0.001 do
            # Reverse the segment between i and j
            new_route = reverse_segment(route, i, j)
            {true, new_route}
          else
            state
          end
      end

    result
  end

  defp reverse_segment(route, i, j) do
    pre = Enum.take(route, i)
    mid = route |> Enum.drop(i) |> Enum.take(j - i + 1) |> Enum.reverse()
    post = Enum.drop(route, j + 1)
    pre ++ mid ++ post
  end

  defp resequence(stops) do
    stops
    |> Enum.with_index(1)
    |> Enum.map(fn {stop, idx} -> Map.put(stop, :sequence, idx) end)
  end

  # Haversine distance in km between two stop maps
  defp haversine(%{lat: lat1, lng: lng1}, %{lat: lat2, lng: lng2}) do
    r = 6_371.0
    dlat = :math.pi() / 180 * (lat2 - lat1)
    dlng = :math.pi() / 180 * (lng2 - lng1)
    lat1_r = :math.pi() / 180 * lat1
    lat2_r = :math.pi() / 180 * lat2

    a =
      :math.sin(dlat / 2) ** 2 +
        :math.cos(lat1_r) * :math.cos(lat2_r) * :math.sin(dlng / 2) ** 2

    c = 2 * :math.atan2(:math.sqrt(a), :math.sqrt(1 - a))
    r * c
  end

  defp haversine(_, _), do: 0.0
end
