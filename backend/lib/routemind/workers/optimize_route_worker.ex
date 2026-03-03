defmodule Routemind.Workers.OptimizeRouteWorker do
  @moduledoc """
  Oban job that submits a route optimization request to the Python VRP solver.

  This worker is enqueued by `RoutesController.optimize/2` after creating
  a draft route. It:
    1. Loads the route with its stops from the database
    2. Builds the VRP payload (vehicles, stops, distance matrix)
    3. Calls the Python optimizer service via HTTP
    4. Applies the solution (creates route_segments, sets ETAs)
    5. Broadcasts the result to connected fleet channel subscribers

  On failure, Oban retries with exponential backoff (max 3 attempts).
  If the optimizer is unreachable, the route is set to status=draft with
  an error note in metadata so the dispatcher can retry manually.
  """

  use Oban.Worker,
    queue: :optimize,
    max_attempts: 5,
    unique: [period: 120, fields: [:args], states: [:available, :scheduled, :executing]]

  alias Routemind.Routes
  alias Routemind.Optimization
  alias Routemind.Cache
  alias Phoenix.PubSub

  require Logger

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(90)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"route_id" => route_id}, attempt: attempt}) do
    Logger.info("Starting route optimization", route_id: route_id, attempt: attempt)

    with {:ok, route} <- Routes.get_route_with_stops(route_id),
         :ok <- validate_route_for_optimization(route),
         {:ok, _} <- Routes.mark_optimizing(route),
         {:ok, vrp_payload} <- Optimization.build_vrp_payload(route),
         {:ok, solution} <- Optimization.solve(vrp_payload),
         {:ok, updated_route} <- Routes.apply_solution(route, solution) do
      # Bust route cache so dispatchers see fresh data immediately
      Cache.invalidate_route(updated_route.fleet_id, route_id)
      broadcast_optimization_complete(updated_route)
      Logger.info("Route optimization complete",
        route_id: route_id,
        solve_time_ms: updated_route.solve_time_ms,
        total_stops: updated_route.total_stops
      )
      :ok
    else
      {:error, :not_found} ->
        Logger.error("Route not found for optimization", route_id: route_id)
        {:cancel, "route not found"}

      {:error, {:invalid_for_optimization, reason}} ->
        Logger.warning("Route not valid for optimization", route_id: route_id, reason: reason)
        {:cancel, "invalid route: #{reason}"}

      {:error, {:optimizer_error, status}} ->
        Logger.error("Optimizer returned error", route_id: route_id, status: status)
        Routes.mark_optimization_failed(route_id, "Optimizer returned HTTP #{status}")
        {:error, "optimizer error: #{status}"}

      {:error, {:network_error, reason}} ->
        Logger.error("Optimizer unreachable", route_id: route_id, reason: inspect(reason))
        {:error, "optimizer unreachable"}

      {:error, reason} ->
        Logger.error("Optimization failed", route_id: route_id, reason: inspect(reason))
        Routes.mark_optimization_failed(route_id, inspect(reason))
        {:error, "optimization failed"}
    end
  end

  defp validate_route_for_optimization(%{status: status}) when status != "draft" do
    {:error, {:invalid_for_optimization, "route is #{status}, expected draft"}}
  end

  defp validate_route_for_optimization(%{total_stops: stops}) when stops < 2 do
    {:error, {:invalid_for_optimization, "route has fewer than 2 stops"}}
  end

  defp validate_route_for_optimization(_route), do: :ok

  defp broadcast_optimization_complete(route) do
    PubSub.broadcast(
      Routemind.PubSub,
      "fleet:#{route.fleet_id}",
      {:route_status_changed, %{
        route_id: route.id,
        old_status: "optimizing",
        new_status: "ready",
        total_stops: route.total_stops,
        total_distance_m: route.total_distance_m
      }}
    )
  end
end
