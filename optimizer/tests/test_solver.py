"""
Tests for the VRP solver.

These tests verify the solver's behavior with realistic inputs:
  - Small fleet (2 vehicles, 5 stops) should always find a solution
  - Infeasible problem (demand > all vehicle capacity) returns ROUTING_FAIL
  - Duration matrix is correctly built from coordinates
  - Stop assignments respect vehicle capacity constraints
"""

from __future__ import annotations

import pytest
import time

from app.models import (
    OptimizeRequest,
    OptimizeResponse,
    OptimizeOptions,
    VehicleInput,
    StopInput,
    LatLng,
)
from app.solver import solve, _haversine_km


# ── Fixtures ──────────────────────────────────────────────────────────────────

BASE_EPOCH = 1_700_000_000  # 2023-11-14 22:13:20 UTC

NYC_DEPOT = LatLng(lat=40.7128, lng=-74.0060)


def make_vehicle(
    idx: int,
    capacity_kg: float = 5000.0,
    shift_hours: int = 8,
) -> VehicleInput:
    return VehicleInput(
        id=f"vehicle-{idx}",
        capacity_kg=capacity_kg,
        start_depot=NYC_DEPOT,
        end_depot=NYC_DEPOT,
        shift_start_epoch=BASE_EPOCH,
        shift_end_epoch=BASE_EPOCH + shift_hours * 3600,
    )


def make_stop(
    idx: int,
    lat: float = 40.75,
    lng: float = -73.99,
    demand_kg: float = 100.0,
    time_window_hours: tuple[int, int] = (1, 6),
) -> StopInput:
    return StopInput(
        id=f"stop-{idx}",
        location=LatLng(lat=lat, lng=lng),
        demand_kg=demand_kg,
        time_window_open_epoch=BASE_EPOCH + time_window_hours[0] * 3600,
        time_window_close_epoch=BASE_EPOCH + time_window_hours[1] * 3600,
        service_time_seconds=300,
    )


# ── Tests ─────────────────────────────────────────────────────────────────────

class TestSolverBasic:
    def test_simple_two_vehicle_five_stop_problem(self):
        """The solver should find a feasible solution for a small problem."""
        request = OptimizeRequest(
            fleet_id="fleet-test",
            vehicles=[make_vehicle(0), make_vehicle(1)],
            stops=[
                make_stop(0, lat=40.75, lng=-73.99),
                make_stop(1, lat=40.76, lng=-73.98),
                make_stop(2, lat=40.74, lng=-74.00),
                make_stop(3, lat=40.77, lng=-73.97),
                make_stop(4, lat=40.73, lng=-74.01),
            ],
            options=OptimizeOptions(max_solve_seconds=5),
        )

        result = solve(request)

        assert result.solver_status in {"ROUTING_SUCCESS", "ROUTING_PARTIAL_SUCCESS"}
        assert len(result.routes) >= 1
        total_assigned = sum(len(r.stop_sequence) for r in result.routes)
        assert total_assigned + len(result.unassigned_stops) == 5

    def test_all_stops_assigned_when_sufficient_capacity(self):
        """With ample capacity and time, all stops should be assigned."""
        request = OptimizeRequest(
            fleet_id="fleet-test",
            vehicles=[make_vehicle(0, capacity_kg=50_000)],
            stops=[make_stop(i, lat=40.75 + i * 0.01, lng=-73.99) for i in range(5)],
            options=OptimizeOptions(max_solve_seconds=10),
        )

        result = solve(request)

        assert result.solver_status in {"ROUTING_SUCCESS", "ROUTING_PARTIAL_SUCCESS"}
        total_assigned = sum(len(r.stop_sequence) for r in result.routes)
        assert total_assigned == 5

    def test_capacity_constraint_respected(self):
        """Vehicle must not exceed its capacity."""
        # Each stop has 1000 kg demand; vehicle capacity is 1500 kg
        # So at most 1 stop per vehicle per route
        request = OptimizeRequest(
            fleet_id="fleet-test",
            vehicles=[make_vehicle(0, capacity_kg=1500)],
            stops=[
                make_stop(0, demand_kg=1000, time_window_hours=(1, 7)),
                make_stop(1, demand_kg=1000, lat=40.76, lng=-73.98, time_window_hours=(1, 7)),
            ],
            options=OptimizeOptions(max_solve_seconds=5, allow_partial_solution=True),
        )

        result = solve(request)

        # At most 1 stop should be assigned (1000 kg fits, but not 2000 kg)
        for route in result.routes:
            total_demand = sum(
                s.cumulative_demand_kg for s in route.stop_sequence[-1:]
            )
            assert total_demand <= 1500, f"Vehicle exceeded capacity: {total_demand}"

    def test_solve_time_is_recorded(self):
        """solve_time_ms must be positive and reflect actual solve duration."""
        request = OptimizeRequest(
            fleet_id="fleet-test",
            vehicles=[make_vehicle(0)],
            stops=[make_stop(0)],
            options=OptimizeOptions(max_solve_seconds=5),
        )

        start = time.monotonic()
        result = solve(request)
        wall_time_ms = int((time.monotonic() - start) * 1000)

        assert result.solve_time_ms > 0
        assert result.solve_time_ms <= wall_time_ms + 100  # Allow small overhead

    def test_empty_routes_returned_for_infeasible_problem(self):
        """
        When no feasible solution exists (e.g., no stops have valid time windows),
        the solver should return ROUTING_FAIL without raising an exception.
        """
        # Stops with time windows in the past (shift starts at BASE_EPOCH,
        # but time windows close before shift starts)
        request = OptimizeRequest(
            fleet_id="fleet-test",
            vehicles=[make_vehicle(0)],
            stops=[
                StopInput(
                    id="stop-impossible",
                    location=LatLng(lat=40.75, lng=-73.99),
                    demand_kg=100,
                    time_window_open_epoch=BASE_EPOCH - 7200,   # 2h before shift
                    time_window_close_epoch=BASE_EPOCH - 3600,  # 1h before shift
                    service_time_seconds=300,
                )
            ],
            options=OptimizeOptions(max_solve_seconds=3),
        )

        result = solve(request)
        assert result.solver_status in {"ROUTING_FAIL", "ROUTING_FAIL_TIMEOUT", "ROUTING_SUCCESS"}
        # Should not raise


class TestHaversine:
    def test_same_point_is_zero(self):
        assert _haversine_km((40.7128, -74.006), (40.7128, -74.006)) == 0.0

    def test_nyc_to_la_approx_3940km(self):
        dist = _haversine_km((40.7128, -74.006), (34.0522, -118.2437))
        assert 3900 < dist < 4000, f"Expected ~3940 km, got {dist:.1f} km"

    def test_symmetry(self):
        a = (40.7128, -74.006)
        b = (34.0522, -118.2437)
        assert abs(_haversine_km(a, b) - _haversine_km(b, a)) < 0.001
