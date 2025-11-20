"""
RouteMind Optimization Service — FastAPI application.

Exposes a single primary endpoint POST /optimize that accepts a VRP
problem and returns an optimized route assignment.

The service is stateless — all state lives in the Elixir database.
Multiple instances can run in parallel (each Gunicorn worker is independent).
"""

from __future__ import annotations

import logging
import time
from contextlib import asynccontextmanager
from typing import AsyncGenerator

from fastapi import FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .models import OptimizeRequest, OptimizeResponse
from .solver import solve

# Configure structured logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s %(message)s",
)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncGenerator[None, None]:
    logger.info("RouteMind optimizer starting up")
    # Pre-warm: import OR-Tools modules to avoid cold start on first request
    from ortools.constraint_solver import pywrapcp  # noqa: F401
    logger.info("OR-Tools loaded and ready")
    yield
    logger.info("RouteMind optimizer shutting down")


app = FastAPI(
    title="RouteMind Optimization Service",
    description="OR-Tools VRP solver for fleet route optimization",
    version="0.1.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:4000"],  # Only accept calls from the Elixir backend
    allow_methods=["POST", "GET"],
    allow_headers=["Content-Type"],
)


@app.middleware("http")
async def log_requests(request: Request, call_next):
    start = time.monotonic()
    response = await call_next(request)
    duration_ms = int((time.monotonic() - start) * 1000)
    logger.info(
        "%s %s %d %dms",
        request.method,
        request.url.path,
        response.status_code,
        duration_ms,
    )
    return response


@app.get("/health")
async def health() -> dict:
    """Health check endpoint for load balancer and container orchestration."""
    return {"status": "ok", "service": "routemind-optimizer", "version": "0.1.0"}


@app.post("/optimize", response_model=OptimizeResponse)
async def optimize(request: OptimizeRequest) -> OptimizeResponse:
    """
    Solve a Vehicle Routing Problem with Time Windows (CVRPTW).

    Accepts a fleet of vehicles with capacities and time windows, a list
    of stops with demands and time windows, and an optional pre-computed
    duration matrix.

    Returns optimized route assignments or ROUTING_FAIL if no feasible
    solution exists within the configured time limit.
    """
    logger.info(
        "Optimization request fleet=%s vehicles=%d stops=%d timeout=%ds",
        request.fleet_id,
        len(request.vehicles),
        len(request.stops),
        request.options.max_solve_seconds,
    )

    if len(request.stops) > 500:
        raise HTTPException(
            status_code=422,
            detail="Maximum 500 stops per request. Split into multiple requests.",
        )

    if len(request.vehicles) > 50:
        raise HTTPException(
            status_code=422,
            detail="Maximum 50 vehicles per request.",
        )

    result = solve(request)

    logger.info(
        "Optimization complete fleet=%s status=%s routes=%d unassigned=%d time=%dms",
        request.fleet_id,
        result.solver_status,
        len(result.routes),
        len(result.unassigned_stops),
        result.solve_time_ms,
    )

    return result


@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception) -> JSONResponse:
    logger.exception("Unhandled exception in optimizer: %s", exc)
    return JSONResponse(
        status_code=500,
        content={
            "solver_status": "INTERNAL_ERROR",
            "solve_time_ms": 0,
            "routes": [],
            "unassigned_stops": [],
            "error_message": "An internal error occurred in the optimizer service",
        },
    )
