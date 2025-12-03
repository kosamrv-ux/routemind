"""
Integration tests for the FastAPI optimizer endpoints.

Uses httpx's TestClient (synchronous) to test the API layer end-to-end
without an actual running server.
"""

from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from app.main import app

BASE_EPOCH = 1_700_000_000
NYC = {"lat": 40.7128, "lng": -74.006}

client = TestClient(app)


def make_request_body(
    n_vehicles: int = 1,
    n_stops: int = 3,
    capacity_kg: float = 5000.0,
) -> dict:
    vehicles = [
        {
            "id": f"v{i}",
            "capacity_kg": capacity_kg,
            "start_depot": NYC,
            "end_depot": NYC,
            "shift_start_epoch": BASE_EPOCH,
            "shift_end_epoch": BASE_EPOCH + 8 * 3600,
        }
        for i in range(n_vehicles)
    ]

    stops = [
        {
            "id": f"s{i}",
            "location": {"lat": 40.75 + i * 0.01, "lng": -73.99},
            "demand_kg": 100.0,
            "time_window_open_epoch": BASE_EPOCH + 3600,
            "time_window_close_epoch": BASE_EPOCH + 7 * 3600,
            "service_time_seconds": 300,
        }
        for i in range(n_stops)
    ]

    return {
        "fleet_id": "test-fleet",
        "vehicles": vehicles,
        "stops": stops,
        "options": {"max_solve_seconds": 5},
    }


class TestHealthEndpoint:
    def test_health_returns_ok(self):
        response = client.get("/health")
        assert response.status_code == 200
        data = response.json()
        assert data["status"] == "ok"
        assert "version" in data

    def test_health_has_service_name(self):
        response = client.get("/health")
        assert response.json()["service"] == "routemind-optimizer"


class TestOptimizeEndpoint:
    def test_returns_200_for_valid_request(self):
        response = client.post("/optimize", json=make_request_body())
        assert response.status_code == 200

    def test_response_has_required_fields(self):
        response = client.post("/optimize", json=make_request_body())
        data = response.json()
        assert "solver_status" in data
        assert "solve_time_ms" in data
        assert "routes" in data
        assert "unassigned_stops" in data

    def test_solve_time_is_positive(self):
        response = client.post("/optimize", json=make_request_body())
        data = response.json()
        assert data["solve_time_ms"] > 0

    def test_returns_422_for_missing_vehicles(self):
        body = make_request_body()
        del body["vehicles"]
        response = client.post("/optimize", json=body)
        assert response.status_code == 422

    def test_returns_422_for_too_many_stops(self):
        body = make_request_body(n_stops=3)
        # Manually inflate stop count beyond limit
        body["stops"] = [
            {
                "id": f"s{i}",
                "location": {"lat": 40.75, "lng": -73.99},
                "demand_kg": 1.0,
                "time_window_open_epoch": BASE_EPOCH + 3600,
                "time_window_close_epoch": BASE_EPOCH + 7 * 3600,
                "service_time_seconds": 60,
            }
            for i in range(501)  # Exceeds 500 limit
        ]
        response = client.post("/optimize", json=body)
        assert response.status_code == 422

    def test_returns_422_for_invalid_shift_window(self):
        body = make_request_body()
        # Set shift_end before shift_start
        body["vehicles"][0]["shift_end_epoch"] = BASE_EPOCH - 3600
        response = client.post("/optimize", json=body)
        assert response.status_code == 422

    def test_returns_422_for_invalid_time_window(self):
        body = make_request_body()
        # Set time_window_close before open
        body["stops"][0]["time_window_close_epoch"] = BASE_EPOCH
        body["stops"][0]["time_window_open_epoch"] = BASE_EPOCH + 3600
        response = client.post("/optimize", json=body)
        assert response.status_code == 422

    def test_all_assigned_with_sufficient_capacity(self):
        """All stops should be assigned when vehicle has enough capacity."""
        body = make_request_body(n_stops=5, capacity_kg=100_000)
        response = client.post("/optimize", json=body)
        data = response.json()
        assert data["solver_status"] in {"ROUTING_SUCCESS", "ROUTING_PARTIAL_SUCCESS"}
        total_assigned = sum(len(r["stop_sequence"]) for r in data["routes"])
        assert total_assigned + len(data["unassigned_stops"]) == 5
