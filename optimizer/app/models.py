"""
Pydantic models for the VRP optimization API.

These models define the contract between the Elixir backend (client)
and the Python OR-Tools solver (server). Field names use snake_case
throughout to match the Elixir serializer conventions.
"""

from __future__ import annotations

from typing import Optional
from pydantic import BaseModel, Field, model_validator


class LatLng(BaseModel):
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)


class VehicleInput(BaseModel):
    id: str
    capacity_kg: float = Field(gt=0)
    capacity_volume_m3: Optional[float] = Field(default=None, gt=0)
    start_depot: LatLng
    end_depot: LatLng
    shift_start_epoch: int = Field(ge=0, description="Unix timestamp for shift start")
    shift_end_epoch: int = Field(ge=0, description="Unix timestamp for shift end")

    @model_validator(mode="after")
    def validate_shift_window(self) -> "VehicleInput":
        if self.shift_end_epoch <= self.shift_start_epoch:
            raise ValueError("shift_end_epoch must be after shift_start_epoch")
        return self


class StopInput(BaseModel):
    id: str
    location: LatLng
    demand_kg: float = Field(ge=0)
    demand_volume_m3: Optional[float] = Field(default=None, ge=0)
    time_window_open_epoch: int = Field(ge=0)
    time_window_close_epoch: int = Field(ge=0)
    service_time_seconds: int = Field(ge=0, le=7200, description="Dwell time at this stop")
    priority: int = Field(default=5, ge=1, le=10)

    @model_validator(mode="after")
    def validate_time_window(self) -> "StopInput":
        if self.time_window_close_epoch <= self.time_window_open_epoch:
            raise ValueError("time_window_close_epoch must be after time_window_open_epoch")
        return self


class OptimizeOptions(BaseModel):
    max_solve_seconds: int = Field(default=20, ge=1, le=120)
    first_solution_strategy: str = Field(
        default="CHRISTOFIDES",
        description="OR-Tools first solution strategy name",
    )
    local_search_metaheuristic: str = Field(
        default="GUIDED_LOCAL_SEARCH",
        description="OR-Tools local search metaheuristic name",
    )
    allow_partial_solution: bool = Field(
        default=False,
        description="If True, return best solution even if not all stops can be served",
    )


class OptimizeRequest(BaseModel):
    fleet_id: str
    vehicles: list[VehicleInput] = Field(min_length=1, max_length=50)
    stops: list[StopInput] = Field(min_length=1, max_length=500)
    # Pre-computed distance matrix (seconds). If absent, straight-line is used.
    # Shape: (len(vehicles) + len(stops)) x (len(vehicles) + len(stops))
    duration_matrix_seconds: Optional[list[list[int]]] = Field(default=None)
    options: OptimizeOptions = Field(default_factory=OptimizeOptions)


class AssignedStopResult(BaseModel):
    stop_id: str
    sequence: int
    arrival_epoch: int
    departure_epoch: int
    cumulative_demand_kg: float


class RouteResult(BaseModel):
    vehicle_id: str
    stop_sequence: list[AssignedStopResult]
    total_distance_m: int
    total_duration_s: int
    total_demand_kg: float
    first_departure_epoch: int
    last_arrival_epoch: int


class OptimizeResponse(BaseModel):
    solver_status: str
    solve_time_ms: int
    routes: list[RouteResult]
    unassigned_stops: list[str] = Field(default_factory=list)
    objective_value: Optional[int] = None
    error_message: Optional[str] = None
