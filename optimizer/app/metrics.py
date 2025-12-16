"""
Lightweight in-process metrics for the optimizer service.

Tracks solve counts, timings, and failure rates. Exposed at GET /metrics
as Prometheus-compatible text format so the backend can scrape it.
"""

import time
from collections import defaultdict
from threading import Lock
from typing import Dict

_lock = Lock()
_counters: Dict[str, int] = defaultdict(int)
_histograms: Dict[str, list] = defaultdict(list)

_MAX_HISTOGRAM_SIZE = 1000  # keep only last N samples


def inc(name: str, value: int = 1) -> None:
    """Increment a named counter."""
    with _lock:
        _counters[name] += value


def observe(name: str, value: float) -> None:
    """Record a histogram observation (e.g., solve time in ms)."""
    with _lock:
        buf = _histograms[name]
        buf.append(value)
        if len(buf) > _MAX_HISTOGRAM_SIZE:
            _histograms[name] = buf[-_MAX_HISTOGRAM_SIZE:]


def get_summary() -> dict:
    """Return a snapshot of all metrics."""
    with _lock:
        result: dict = {"counters": dict(_counters), "histograms": {}}
        for name, values in _histograms.items():
            if values:
                sorted_vals = sorted(values)
                n = len(sorted_vals)
                result["histograms"][name] = {
                    "count": n,
                    "min": sorted_vals[0],
                    "max": sorted_vals[-1],
                    "mean": sum(sorted_vals) / n,
                    "p50": sorted_vals[int(n * 0.5)],
                    "p95": sorted_vals[int(n * 0.95)],
                    "p99": sorted_vals[int(n * 0.99)],
                }
        return result


def prometheus_text() -> str:
    """Render metrics in Prometheus text exposition format."""
    summary = get_summary()
    lines = []

    for name, value in summary["counters"].items():
        safe = name.replace(".", "_").replace("-", "_")
        lines.append(f"# TYPE {safe} counter")
        lines.append(f"{safe}_total {value}")

    for name, hist in summary["histograms"].items():
        safe = name.replace(".", "_").replace("-", "_")
        lines.append(f"# TYPE {safe} summary")
        for quantile, key in [(0.5, "p50"), (0.95, "p95"), (0.99, "p99")]:
            lines.append(f'{safe}{{quantile="{quantile}"}} {hist[key]:.3f}')
        lines.append(f"{safe}_count {hist['count']}")
        lines.append(f"{safe}_sum {hist['mean'] * hist['count']:.3f}")

    return "\n".join(lines) + "\n"


class Timer:
    """Context manager that records elapsed time to a histogram metric."""

    def __init__(self, metric_name: str):
        self.metric_name = metric_name
        self._start: float = 0.0

    def __enter__(self) -> "Timer":
        self._start = time.perf_counter()
        return self

    def __exit__(self, *_) -> None:
        elapsed_ms = (time.perf_counter() - self._start) * 1000
        observe(self.metric_name, elapsed_ms)
