"""Tests for the optimizer metrics module."""

import pytest
from app.metrics import inc, observe, get_summary, prometheus_text, Timer


def _reset():
    """Clear module-level metric state between tests."""
    import app.metrics as m
    with m._lock:
        m._counters.clear()
        m._histograms.clear()


@pytest.fixture(autouse=True)
def clean_metrics():
    _reset()
    yield
    _reset()


class TestCounters:
    def test_inc_increments_by_one(self):
        inc("solves.total")
        assert get_summary()["counters"]["solves.total"] == 1

    def test_inc_by_value(self):
        inc("solves.total", 5)
        assert get_summary()["counters"]["solves.total"] == 5

    def test_multiple_incs_accumulate(self):
        inc("solves.total")
        inc("solves.total")
        inc("solves.total")
        assert get_summary()["counters"]["solves.total"] == 3

    def test_separate_counters_are_independent(self):
        inc("solves.total")
        inc("solves.failed")
        summary = get_summary()["counters"]
        assert summary["solves.total"] == 1
        assert summary["solves.failed"] == 1


class TestHistograms:
    def test_observe_records_value(self):
        observe("solve_time_ms", 120.5)
        hist = get_summary()["histograms"]["solve_time_ms"]
        assert hist["count"] == 1
        assert hist["min"] == 120.5
        assert hist["max"] == 120.5

    def test_percentiles_calculated_correctly(self):
        # Insert 100 values 1–100
        for v in range(1, 101):
            observe("latency", float(v))

        hist = get_summary()["histograms"]["latency"]
        assert hist["count"] == 100
        assert hist["p50"] == pytest.approx(50.0, abs=2)
        assert hist["p95"] == pytest.approx(95.0, abs=2)

    def test_histogram_capped_at_max_size(self):
        import app.metrics as m
        for i in range(m._MAX_HISTOGRAM_SIZE + 50):
            observe("latency", float(i))

        import app.metrics as mx
        assert len(mx._histograms["latency"]) == mx._MAX_HISTOGRAM_SIZE


class TestPrometheusText:
    def test_prometheus_text_includes_counters(self):
        inc("solves.total", 3)
        text = prometheus_text()
        assert "solves_total_total 3" in text

    def test_prometheus_text_includes_histograms(self):
        for v in [10.0, 20.0, 30.0]:
            observe("solve_time_ms", v)
        text = prometheus_text()
        assert "solve_time_ms" in text
        assert 'quantile="0.5"' in text


class TestTimer:
    def test_timer_records_elapsed_time(self):
        import time
        with Timer("test.operation"):
            time.sleep(0.01)

        hist = get_summary()["histograms"]["test.operation"]
        assert hist["count"] == 1
        assert hist["min"] >= 10.0  # at least 10ms
