defmodule Routemind.Optimization do
  @moduledoc """
  Context for the Python OR-Tools optimizer integration.

  Responsible for:
    - Building VRP payloads from Elixir route data
    - Calling the Python optimizer service via HTTP
    - Parsing and validating the solution response

  Uses Tesla with the Hackney adapter and a connection pool.
  All calls are made within Oban worker processes, never blocking
  the Phoenix request/response cycle.
  """

  require Logger

  alias Routemind.Routes.Route
  alias Routemind.Stops.Stop

  @doc """
  Builds a VRP payload from a route with preloaded segments/stops.
  The payload structure matches the Python optimizer's OptimizeRequest schema.
  """
  def build_vrp_payload(%Route{} = route) do
    fleet = route.fleet

    vehicles =
      route.segments
      |> Enum.map(& &1.vehicle)
      |> Enum.uniq_by(& &1.id)
      |> Enum.map(&build_vehicle_payload(&1, fleet))

    stops =
      route.segments
      |> Enum.flat_map(&[&1.from_stop, &1.to_stop])
      |> Enum.uniq_by(& &1.id)
      |> Enum.reject(&(&1.stop_type == "depot"))
      |> Enum.map(&build_stop_payload/1)

    if Enum.empty?(vehicles) or Enum.empty?(stops) do
      {:error, :empty_vrp_payload}
    else
      {:ok, %{
        fleet_id: route.fleet_id,
        vehicles: vehicles,
        stops: stops,
        options: %{
          max_solve_seconds: 20,
          first_solution_strategy: "CHRISTOFIDES",
          allow_partial_solution: false
        }
      }}
    end
  end

  @doc """
  Sends the VRP payload to the Python optimizer service.
  Returns {:ok, solution} or {:error, reason}.
  """
  def solve(vrp_payload) do
    client = build_client()

    case Tesla.post(client, "/optimize", vrp_payload) do
      {:ok, %{status: 200, body: body}} ->
        Logger.info("Optimizer solve complete",
          status: body["solver_status"],
          routes: length(body["routes"] || []),
          unassigned: length(body["unassigned_stops"] || []),
          solve_time_ms: body["solve_time_ms"]
        )
        {:ok, body}

      {:ok, %{status: 422, body: body}} ->
        {:error, {:invalid_vrp, body["detail"] || "Validation error"}}

      {:ok, %{status: status}} ->
        {:error, {:optimizer_error, status}}

      {:error, reason} ->
        {:error, {:network_error, reason}}
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────────

  defp build_client do
    base_url = Application.get_env(:routemind, :optimizer)[:url] || "http://localhost:8000"
    timeout_ms = Application.get_env(:routemind, :optimizer)[:timeout_ms] || 30_000

    Tesla.client([
      {Tesla.Middleware.BaseUrl, base_url},
      Tesla.Middleware.JSON,
      {Tesla.Middleware.Timeout, timeout: timeout_ms},
      {Tesla.Middleware.Retry,
        delay: 500,
        max_retries: 2,
        should_retry: fn
          {:ok, %{status: status}} when status in [429, 503] -> true
          {:error, _} -> true
          _ -> false
        end}
    ])
  end

  defp build_vehicle_payload(vehicle, fleet) do
    {depot_lng, depot_lat} =
      case fleet.depot_location do
        %Geo.Point{coordinates: {lng, lat}} -> {lng, lat}
        _ -> {-74.006, 40.7128}  # Default to NYC
      end

    shift_start = DateTime.utc_now()
    shift_end = DateTime.add(shift_start, 8 * 3600, :second)

    %{
      id: vehicle.id,
      capacity_kg: vehicle.capacity_kg,
      capacity_volume_m3: vehicle.capacity_volume_m3,
      start_depot: %{lat: depot_lat, lng: depot_lng},
      end_depot: %{lat: depot_lat, lng: depot_lng},
      shift_start_epoch: DateTime.to_unix(shift_start),
      shift_end_epoch: DateTime.to_unix(shift_end)
    }
  end

  defp build_stop_payload(%Stop{} = stop) do
    {lng, lat} =
      case stop.location do
        %Geo.Point{coordinates: {lng, lat}} -> {lng, lat}
        _ -> {-74.006, 40.7128}
      end

    now = DateTime.utc_now()
    window_open = stop.time_window_open || DateTime.add(now, 3600, :second)
    window_close = stop.time_window_close || DateTime.add(now, 8 * 3600, :second)

    %{
      id: stop.id,
      location: %{lat: lat, lng: lng},
      demand_kg: Decimal.to_float(stop.demand_kg || Decimal.new(0)),
      time_window_open_epoch: DateTime.to_unix(window_open),
      time_window_close_epoch: DateTime.to_unix(window_close),
      service_time_seconds: stop.service_time_s || 300,
      priority: stop.priority || 5
    }
  end
end
