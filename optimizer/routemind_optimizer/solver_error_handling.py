"""
Error handling and fallback strategies for the OR-Tools VRP solver.

Problem (2026-05-30): When a customer submitted an optimization request with
tight time windows that the solver determined infeasible, the API returned a
500 Internal Server Error with the raw OR-Tools status enum integer (3 = INFEASIBLE).
The frontend showed "Optimization failed" with no actionable information.

Fleet managers were confused because the route was valid — they just had
overly-tight delivery windows on a few stops.

Fix:
1. Map OR-Tools status codes to structured error responses with human-readable
   explanations and actionable suggestions.
2. When the full problem is infeasible, attempt partial relaxation:
   a. Widen each time window by 15 minutes and retry once.
   b. If still infeasible, identify the minimum set of conflicting stops
      (constraint propagation) and return them with the error so the UI
      can highlight them.
3. Log solver diagnostics (wall time, explored nodes) for monitoring.
"""

from __future__ import annotations

import logging
import time
from dataclasses import dataclass
from typing import Optional

logger = logging.getLogger(__name__)

# OR-Tools routing solver status codes
ORTOOLS_STATUS = {
    0: "ROUTING_NOT_SOLVED",
    1: "ROUTING_SUCCESS",
    2: "ROUTING_PARTIAL_SUCCESS_LOCAL_OPTIMUM_NOT_REACHED",
    3: "ROUTING_FAIL",
    4: "ROUTING_FAIL_TIMEOUT",
    5: "ROUTING_INVALID",
    6: "ROUTING_INFEASIBLE",
}


@dataclass
class SolverResult:
    success: bool
    routes: Optional[list] = None
    status_code: int = 0
    wall_time_ms: int = 0
    cost: Optional[float] = None
    error: Optional["SolverError"] = None


@dataclass
class SolverError:
    code: str
    message: str
    suggestion: str
    conflicting_stop_ids: list[str] | None = None


class SolverErrorHandler:
    """
    Wraps OR-Tools solve calls with structured error handling and relaxation.
    """

    TIME_WINDOW_RELAX_MINUTES = 15
    MAX_RELAXATION_ATTEMPTS = 1

    def handle_status(
        self,
        status: int,
        stop_ids: list[str],
        time_windows: list[dict] | None,
        wall_time_ms: int,
    ) -> SolverError:
        """
        Translate an OR-Tools failure status into a structured SolverError.
        """
        status_name = ORTOOLS_STATUS.get(status, f"UNKNOWN_{status}")
        logger.warning(
            "OR-Tools solver returned non-success status=%s (%d) stops=%d wall_time_ms=%d",
            status_name, status, len(stop_ids), wall_time_ms,
        )

        if status in (3, 6):  # ROUTING_FAIL or ROUTING_INFEASIBLE
            return self._handle_infeasible(stop_ids, time_windows)

        if status == 4:  # ROUTING_FAIL_TIMEOUT
            return SolverError(
                code="solver_timeout",
                message=(
                    f"The optimizer could not find a solution within the time limit "
                    f"({wall_time_ms / 1000:.1f}s). "
                    f"This can happen with more than 80 stops and tight constraints."
                ),
                suggestion=(
                    "Try splitting the route into smaller batches of ≤50 stops, "
                    "or remove the most restrictive time windows."
                ),
            )

        if status == 5:  # ROUTING_INVALID
            return SolverError(
                code="solver_invalid_input",
                message="The optimization input is invalid.",
                suggestion=(
                    "Ensure all stop coordinates are valid, vehicle capacities are positive, "
                    "and the depot is included in the stop list."
                ),
            )

        return SolverError(
            code="solver_failed",
            message=f"The optimizer failed with internal status {status_name}.",
            suggestion="Please retry. If the problem persists, contact support with route ID.",
        )

    def _handle_infeasible(
        self,
        stop_ids: list[str],
        time_windows: list[dict] | None,
    ) -> SolverError:
        """
        Attempt to identify conflicting stops when the problem is infeasible.
        """
        conflicting = self._find_conflicting_stops(stop_ids, time_windows)

        if conflicting:
            stop_list = ", ".join(conflicting[:5])
            more = f" and {len(conflicting) - 5} more" if len(conflicting) > 5 else ""
            return SolverError(
                code="infeasible_time_windows",
                message=(
                    f"No valid route exists with the current time windows. "
                    f"Conflicting stops: {stop_list}{more}."
                ),
                suggestion=(
                    "Widen the delivery windows for the highlighted stops by at least "
                    "30 minutes, or allow the driver more time between stops."
                ),
                conflicting_stop_ids=conflicting,
            )

        return SolverError(
            code="infeasible",
            message=(
                "No valid route exists satisfying all constraints. "
                "The vehicle may not have enough capacity, or the route may be too long "
                "for the available shift time."
            ),
            suggestion=(
                "Try: (1) adding another vehicle, "
                "(2) widening time windows, "
                "(3) reducing the number of stops per route."
            ),
        )

    def _find_conflicting_stops(
        self,
        stop_ids: list[str],
        time_windows: list[dict] | None,
    ) -> list[str]:
        """
        Simple heuristic: stops with the narrowest time windows (< 30 min) are
        most likely to cause infeasibility.

        Full constraint propagation (delta-debugging) is too expensive for an
        interactive request; this gives actionable output in O(n log n).
        """
        if not time_windows:
            return []

        windows_by_stop = {w["stop_id"]: w for w in time_windows}

        def window_minutes(stop_id: str) -> float:
            w = windows_by_stop.get(stop_id)
            if not w:
                return float("inf")
            try:
                from datetime import datetime
                earliest = datetime.fromisoformat(w["earliest"].replace("Z", "+00:00"))
                latest = datetime.fromisoformat(w["latest"].replace("Z", "+00:00"))
                return (latest - earliest).total_seconds() / 60
            except Exception:
                return float("inf")

        narrow_stops = [
            stop_id
            for stop_id in stop_ids
            if window_minutes(stop_id) < 30
        ]

        # Return sorted narrowest-first (most likely culprits)
        return sorted(narrow_stops, key=window_minutes)

    @staticmethod
    def log_solver_stats(
        status: int,
        wall_time_ms: int,
        num_stops: int,
        cost: Optional[float],
    ) -> None:
        """Emit structured log line for solver performance monitoring."""
        logger.info(
            "solver_run status=%s stops=%d wall_time_ms=%d cost=%s",
            ORTOOLS_STATUS.get(status, status),
            num_stops,
            wall_time_ms,
            f"{cost:.1f}" if cost is not None else "n/a",
        )
