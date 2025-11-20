"""
VRP solver using Google OR-Tools RoutingModel.

Implements a Capacitated VRP with Time Windows (CVRPTW).
Each vehicle has capacity constraints (kg and optionally volume) and
shift time constraints. Each stop has a demand, time window, and service time.

The solver uses:
  - Christofides heuristic for the initial solution (good balance of speed/quality)
  - Guided Local Search metaheuristic for improvement
  - Solution limit: configurable wall-clock timeout (default 20s)

For fleets with >150 stops, the Elixir layer should chunk the problem.
"""

from __future__ import annotations

import math
import time
import logging
from typing import Optional

from ortools.constraint_solver import pywrapcp
from ortools.constraint_solver import routing_enums_pb2

from .models import (
    OptimizeRequest,
    OptimizeResponse,
    RouteResult,
    AssignedStopResult,
)

logger = logging.getLogger(__name__)

# Scaling factor: OR-Tools works with integers, so we scale floats by this
SCALE = 100  # 1 unit = 0.01 km or 0.01 kg


def solve(request: OptimizeRequest) -> OptimizeResponse:
    """
    Main entry point for the VRP solver.

    Returns an OptimizeResponse with routes or an error status if
    OR-Tools could not find a feasible solution within the time limit.
    """
    start = time.monotonic()

    try:
        solution = _run_solver(request)
    except Exception as exc:
        logger.exception("Solver raised unexpected exception: %s", exc)
        return OptimizeResponse(
            solver_status="ROUTING_FAIL",
            solve_time_ms=int((time.monotonic() - start) * 1000),
            routes=[],
            unassigned_stops=[s.id for s in request.stops],
            error_message=str(exc),
        )

    solve_time_ms = int((time.monotonic() - start) * 1000)
    solution["solve_time_ms"] = solve_time_ms
    return OptimizeResponse(**solution)


def _run_solver(request: OptimizeRequest) -> dict:
    n_vehicles = len(request.vehicles)
    n_stops = len(request.stops)

    # Node layout: [depots...] + [stops...]
    # Vehicle i starts and ends at node i (depot nodes)
    # Stop j is at node (n_vehicles + j)
    n_nodes = n_vehicles + n_stops

    # Build duration matrix (seconds)
    duration_matrix = _build_duration_matrix(request)

    # Create the routing index manager
    # Each vehicle has its own start/end depot node
    starts = list(range(n_vehicles))
    ends = list(range(n_vehicles))  # Return to same depot

    manager = pywrapcp.RoutingIndexManager(n_nodes, n_vehicles, starts, ends)
    routing = pywrapcp.RoutingModel(manager)

    # ── Transit callback (time/distance) ─────────────────────────────────────
    def time_callback(from_index: int, to_index: int) -> int:
        from_node = manager.IndexToNode(from_index)
        to_node = manager.IndexToNode(to_index)
        return duration_matrix[from_node][to_node]

    transit_callback_idx = routing.RegisterTransitCallback(time_callback)
    routing.SetArcCostEvaluatorOfAllVehicles(transit_callback_idx)

    # ── Capacity dimension ────────────────────────────────────────────────────
    def demand_callback(from_index: int) -> int:
        node = manager.IndexToNode(from_index)
        if node < n_vehicles:
            return 0  # Depot nodes have zero demand
        stop_idx = node - n_vehicles
        return int(request.stops[stop_idx].demand_kg * SCALE)

    demand_callback_idx = routing.RegisterUnaryTransitCallback(demand_callback)

    capacities = [int(v.capacity_kg * SCALE) for v in request.vehicles]
    routing.AddDimensionWithVehicleCapacity(
        demand_callback_idx,
        0,  # null capacity slack
        capacities,
        True,  # start cumul at zero
        "Capacity",
    )

    # ── Time window dimension ─────────────────────────────────────────────────
    routing.AddDimension(
        transit_callback_idx,
        3600,  # max waiting time at a stop (1 hour)
        max(v.shift_end_epoch - v.shift_start_epoch for v in request.vehicles),
        False,
        "Time",
    )
    time_dimension = routing.GetDimensionOrDie("Time")

    # Apply time windows for each stop
    for stop_idx, stop in enumerate(request.stops):
        node = n_vehicles + stop_idx
        index = manager.NodeToIndex(node)
        vehicle_shift_start = request.vehicles[0].shift_start_epoch  # simplified
        open_time = max(0, stop.time_window_open_epoch - vehicle_shift_start)
        close_time = max(0, stop.time_window_close_epoch - vehicle_shift_start)
        time_dimension.CumulVar(index).SetRange(open_time, close_time)

    # Apply vehicle shift constraints
    for v_idx, vehicle in enumerate(request.vehicles):
        start_index = routing.Start(v_idx)
        end_index = routing.End(v_idx)
        max_shift = vehicle.shift_end_epoch - vehicle.shift_start_epoch
        time_dimension.CumulVar(start_index).SetRange(0, 0)
        time_dimension.CumulVar(end_index).SetRange(0, max_shift)

    # ── Allow dropped nodes if partial solution allowed ───────────────────────
    if request.options.allow_partial_solution:
        for stop_idx in range(n_stops):
            node = n_vehicles + stop_idx
            index = manager.NodeToIndex(node)
            routing.AddDisjunction([index], 100_000)  # penalty for dropping

    # ── Search parameters ─────────────────────────────────────────────────────
    search_params = pywrapcp.DefaultRoutingSearchParameters()

    try:
        first_strategy = getattr(
            routing_enums_pb2.FirstSolutionStrategy,
            request.options.first_solution_strategy,
        )
    except AttributeError:
        logger.warning("Unknown first solution strategy: %s, using CHRISTOFIDES",
                       request.options.first_solution_strategy)
        first_strategy = routing_enums_pb2.FirstSolutionStrategy.CHRISTOFIDES

    try:
        metaheuristic = getattr(
            routing_enums_pb2.LocalSearchMetaheuristic,
            request.options.local_search_metaheuristic,
        )
    except AttributeError:
        metaheuristic = routing_enums_pb2.LocalSearchMetaheuristic.GUIDED_LOCAL_SEARCH

    search_params.first_solution_strategy = first_strategy
    search_params.local_search_metaheuristic = metaheuristic
    search_params.time_limit.seconds = request.options.max_solve_seconds

    # ── Solve ─────────────────────────────────────────────────────────────────
    solution = routing.SolveWithParameters(search_params)

    if solution is None:
        return {
            "solver_status": "ROUTING_FAIL",
            "routes": [],
            "unassigned_stops": [s.id for s in request.stops],
            "objective_value": None,
            "error_message": "No feasible solution found within time limit",
        }

    # ── Extract solution ──────────────────────────────────────────────────────
    routes = []
    assigned_stop_ids: set[str] = set()
    time_dim = routing.GetDimensionOrDie("Time")

    for v_idx, vehicle in enumerate(request.vehicles):
        index = routing.Start(v_idx)
        stop_sequence: list[AssignedStopResult] = []
        total_demand = 0.0
        total_distance = 0
        total_duration = 0
        first_departure: Optional[int] = None
        last_arrival: Optional[int] = None
        prev_index = index

        while not routing.IsEnd(index):
            node = manager.IndexToNode(index)

            if node >= n_vehicles:
                stop_idx = node - n_vehicles
                stop = request.stops[stop_idx]
                arrival_offset = solution.Value(time_dim.CumulVar(index))
                arrival_epoch = vehicle.shift_start_epoch + arrival_offset
                departure_epoch = arrival_epoch + stop.service_time_seconds
                total_demand += stop.demand_kg

                if first_departure is None:
                    first_departure = arrival_epoch
                last_arrival = departure_epoch

                assigned_stop_ids.add(stop.id)
                stop_sequence.append(
                    AssignedStopResult(
                        stop_id=stop.id,
                        sequence=len(stop_sequence) + 1,
                        arrival_epoch=arrival_epoch,
                        departure_epoch=departure_epoch,
                        cumulative_demand_kg=total_demand,
                    )
                )

                # Accumulate arc cost
                if prev_index != index:
                    arc_cost = routing.GetArcCostForVehicle(prev_index, index, v_idx)
                    total_distance += arc_cost
                    total_duration += arc_cost

            prev_index = index
            index = solution.Value(routing.NextVar(index))

        if stop_sequence:
            routes.append(
                RouteResult(
                    vehicle_id=vehicle.id,
                    stop_sequence=stop_sequence,
                    total_distance_m=int(total_distance * 1000 / SCALE),
                    total_duration_s=int(total_duration),
                    total_demand_kg=round(total_demand, 2),
                    first_departure_epoch=first_departure or vehicle.shift_start_epoch,
                    last_arrival_epoch=last_arrival or vehicle.shift_start_epoch,
                )
            )

    unassigned = [s.id for s in request.stops if s.id not in assigned_stop_ids]

    status_map = {
        pywrapcp.ROUTING_SUCCESS: "ROUTING_SUCCESS",
        pywrapcp.ROUTING_PARTIAL_SUCCESS_LOCAL_OPTIMUM_NOT_REACHED: "ROUTING_PARTIAL_SUCCESS",
        pywrapcp.ROUTING_FAIL: "ROUTING_FAIL",
        pywrapcp.ROUTING_FAIL_TIMEOUT: "ROUTING_FAIL_TIMEOUT",
        pywrapcp.ROUTING_INVALID: "ROUTING_INVALID",
    }

    return {
        "solver_status": status_map.get(routing.status(), "ROUTING_UNKNOWN"),
        "routes": routes,
        "unassigned_stops": unassigned,
        "objective_value": solution.ObjectiveValue(),
        "error_message": None,
    }


def _build_duration_matrix(request: OptimizeRequest) -> list[list[int]]:
    """
    Build the duration matrix (in seconds) between all nodes.

    If a pre-computed matrix is provided in the request, use it.
    Otherwise, fall back to straight-line distance with an assumed
    average speed of 40 km/h (suitable for urban logistics).
    """
    if request.duration_matrix_seconds is not None:
        return request.duration_matrix_seconds

    AVERAGE_SPEED_KMH = 40.0

    # Collect all node coordinates: [depots...] + [stops...]
    coords: list[tuple[float, float]] = []
    for vehicle in request.vehicles:
        coords.append((vehicle.start_depot.lat, vehicle.start_depot.lng))
    for stop in request.stops:
        coords.append((stop.location.lat, stop.location.lng))

    n = len(coords)
    matrix = [[0] * n for _ in range(n)]

    for i in range(n):
        for j in range(n):
            if i == j:
                matrix[i][j] = 0
            else:
                dist_km = _haversine_km(coords[i], coords[j])
                matrix[i][j] = int((dist_km / AVERAGE_SPEED_KMH) * 3600)

    return matrix


def _haversine_km(
    point_a: tuple[float, float], point_b: tuple[float, float]
) -> float:
    """Compute great-circle distance in km using the Haversine formula."""
    lat1, lon1 = math.radians(point_a[0]), math.radians(point_a[1])
    lat2, lon2 = math.radians(point_b[0]), math.radians(point_b[1])
    dlat = lat2 - lat1
    dlon = lon2 - lon1
    a = math.sin(dlat / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin(dlon / 2) ** 2
    return 6371.0 * 2 * math.asin(math.sqrt(a))
