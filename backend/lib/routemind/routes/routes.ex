defmodule Routemind.Routes do
  @moduledoc """
  Context module for route lifecycle management.

  Routes move through statuses: draft → optimizing → ready → dispatched
  → in_progress → completed (or cancelled at any pre-terminal state).

  The optimizer interaction is handled by OptimizeRouteJob (Oban worker),
  which calls into this context to apply solutions.
  """

  import Ecto.Query, warn: false
  require Logger

  alias Routemind.Repo
  alias Routemind.Routes.{Route, RouteSegment}
  alias Routemind.Vehicles.Vehicle

  # ── Queries ──────────────────────────────────────────────────────────────────

  @doc "Returns routes for a fleet, ordered by planned_date desc."
  def list_routes(fleet_id, opts \\ []) do
    status = Keyword.get(opts, :status)
    planned_date = Keyword.get(opts, :planned_date)
    page = Keyword.get(opts, :page, 1)
    per_page = Keyword.get(opts, :per_page, 25)

    Route
    |> where([r], r.fleet_id == ^fleet_id)
    |> filter_by_status(status)
    |> filter_by_date(planned_date)
    |> order_by([r], desc: r.planned_date, desc: r.inserted_at)
    |> offset(^((page - 1) * per_page))
    |> limit(^per_page)
    |> Repo.all()
  end

  def count_routes(fleet_id, opts \\ []) do
    status = Keyword.get(opts, :status)
    planned_date = Keyword.get(opts, :planned_date)

    Route
    |> where([r], r.fleet_id == ^fleet_id)
    |> filter_by_status(status)
    |> filter_by_date(planned_date)
    |> Repo.aggregate(:count, :id)
  end

  def get_route(fleet_id, route_id) do
    case Repo.get_by(Route, id: route_id, fleet_id: fleet_id) do
      nil -> {:error, :not_found}
      route -> {:ok, route}
    end
  end

  def get_route_with_stops(route_id) do
    case Repo.get(Route, route_id) do
      nil -> {:error, :not_found}
      route -> {:ok, Repo.preload(route, segments: [:from_stop, :to_stop, :vehicle, :driver])}
    end
  end

  def get_remaining_segments(route_id, vehicle_id) do
    segments =
      from(rs in RouteSegment,
        where: rs.route_id == ^route_id,
        where: rs.vehicle_id == ^vehicle_id,
        where: rs.status in ["pending", "in_transit"],
        order_by: [asc: rs.sequence_number],
        preload: [:to_stop]
      )
      |> Repo.all()

    {:ok, segments}
  end

  # ── Mutations ─────────────────────────────────────────────────────────────────

  @doc "Creates a draft route and enqueues optimization."
  def create_and_optimize(fleet_id, user_id, attrs) do
    Repo.transaction(fn ->
      attrs_with_fleet = Map.merge(attrs, %{"fleet_id" => fleet_id, "created_by_id" => user_id})

      route =
        %Route{}
        |> Route.create_changeset(attrs_with_fleet)
        |> Repo.insert!()

      # Enqueue optimizer job
      {:ok, job} =
        %{"route_id" => route.id}
        |> Routemind.Workers.OptimizeRouteWorker.new()
        |> Oban.insert()

      # Store job ID for tracking
      route
      |> Ecto.Changeset.cast(%{optimization_job_id: to_string(job.id)}, [:optimization_job_id])
      |> Repo.update!()
    end)
  end

  def mark_optimizing(route) do
    route
    |> Route.optimization_changeset(%{status: "optimizing"})
    |> Repo.update()
  end

  def apply_solution(route, solution) do
    Repo.transaction(fn ->
      # Update route-level stats
      {:ok, updated_route} =
        route
        |> Route.optimization_changeset(%{
          status: "ready",
          solver_status: solution["solver_status"],
          solve_time_ms: solution["solve_time_ms"],
          total_stops: Enum.sum(Enum.map(solution["routes"], fn r -> length(r["stop_sequence"]) end)),
          total_distance_m: Enum.sum(Enum.map(solution["routes"], fn r -> r["total_distance_m"] end))
        })
        |> Repo.update()

      # Create route segments from solution
      Enum.each(solution["routes"], fn route_solution ->
        vehicle_id = route_solution["vehicle_id"]

        Enum.each(route_solution["stop_sequence"], fn stop_assignment ->
          create_segment_from_assignment(route.id, vehicle_id, stop_assignment)
        end)
      end)

      updated_route
    end)
  end

  def mark_optimization_failed(route_id, reason) do
    case Repo.get(Route, route_id) do
      nil ->
        :ok

      route ->
        route
        |> Route.optimization_changeset(%{
          status: "draft",
          solver_status: "FAILED",
          metadata: Map.put(route.metadata, "optimization_error", reason)
        })
        |> Repo.update()
    end
  end

  def dispatch_route(route, vehicle_id, driver_id) do
    Repo.transaction(fn ->
      {:ok, dispatched_route} =
        route
        |> Route.dispatch_changeset(%{})
        |> Repo.update()

      # Assign vehicle and driver to all route segments
      from(rs in RouteSegment, where: rs.route_id == ^route.id)
      |> Repo.update_all(set: [driver_id: driver_id])

      # Update vehicle status
      from(v in Vehicle, where: v.id == ^vehicle_id)
      |> Repo.update_all(set: [
        current_route_id: route.id,
        current_driver_id: driver_id,
        status: "dispatched"
      ])

      dispatched_route
    end)
  end

  # ── Private helpers ───────────────────────────────────────────────────────────

  defp filter_by_status(query, nil), do: query
  defp filter_by_status(query, statuses) when is_list(statuses) do
    where(query, [r], r.status in ^statuses)
  end
  defp filter_by_status(query, status) when is_binary(status) do
    where(query, [r], r.status == ^status)
  end

  defp filter_by_date(query, nil), do: query
  defp filter_by_date(query, date) do
    where(query, [r], r.planned_date == ^date)
  end

  defp create_segment_from_assignment(route_id, vehicle_id, assignment) do
    %RouteSegment{}
    |> Ecto.Changeset.cast(%{
      route_id: route_id,
      vehicle_id: vehicle_id,
      to_stop_id: assignment["stop_id"],
      from_stop_id: assignment["stop_id"],  # Simplified — real impl derives from/to
      sequence_number: assignment["sequence"],
      distance_m: 0,
      duration_s: 0,
      planned_arrival: DateTime.from_unix!(assignment["arrival_epoch"]),
      planned_departure: DateTime.from_unix!(assignment["departure_epoch"]),
      status: "pending"
    }, [:route_id, :vehicle_id, :to_stop_id, :from_stop_id, :sequence_number,
        :distance_m, :duration_s, :planned_arrival, :planned_departure, :status])
    |> Repo.insert!(on_conflict: :nothing)
  end
end
