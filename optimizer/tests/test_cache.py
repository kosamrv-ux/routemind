"""Tests for the duration matrix LRU cache."""

import numpy as np
import pytest
from app.cache import DurationMatrixCache


@pytest.fixture()
def cache():
    return DurationMatrixCache(capacity=4)


def make_matrix(n: int) -> np.ndarray:
    return np.zeros((n, n), dtype=np.int64)


class TestDurationMatrixCache:
    def test_miss_on_empty_cache(self, cache):
        result = cache.get([(40.7, -74.0), (40.8, -74.1)])
        assert result is None

    def test_put_and_get_roundtrip(self, cache):
        coords = [(40.7, -74.0), (40.8, -74.1), (40.9, -74.2)]
        matrix = make_matrix(3)
        matrix[0][1] = 500

        cache.put(coords, matrix)
        result = cache.get(coords)

        assert result is not None
        assert result[0][1] == 500

    def test_order_independence_of_key(self, cache):
        """Same stops in different order should hit the same cache entry."""
        coords_a = [(40.7, -74.0), (40.8, -74.1)]
        coords_b = [(40.8, -74.1), (40.7, -74.0)]
        matrix = make_matrix(2)
        matrix[0][1] = 999

        cache.put(coords_a, matrix)
        result = cache.get(coords_b)

        assert result is not None
        assert result[0][1] == 999

    def test_lru_eviction_when_full(self, cache):
        """Least-recently-used entry is evicted when capacity is exceeded."""
        # Fill cache
        for i in range(4):
            coords = [(float(i), float(i)), (float(i + 1), float(i + 1))]
            cache.put(coords, make_matrix(2))

        # Access entry 0 to make it recently used
        coords_0 = [(0.0, 0.0), (1.0, 1.0)]
        _ = cache.get(coords_0)

        # Add a fifth entry — should evict the LRU (entry 1, not entry 0)
        coords_new = [(99.0, 99.0), (100.0, 100.0)]
        cache.put(coords_new, make_matrix(2))

        # Entry 0 should still be in cache
        assert cache.get(coords_0) is not None

        # Entry 1 (was LRU after we re-accessed 0) should be evicted
        coords_1 = [(1.0, 1.0), (2.0, 2.0)]
        assert cache.get(coords_1) is None

    def test_stats_track_hits_and_misses(self, cache):
        coords = [(40.7, -74.0)]
        cache.get(coords)  # miss
        cache.put(coords, make_matrix(1))
        cache.get(coords)  # hit

        stats = cache.stats()
        assert stats["hits"] == 1
        assert stats["misses"] == 1
        assert stats["hit_rate"] == 0.5

    def test_clear_resets_cache(self, cache):
        coords = [(40.7, -74.0)]
        cache.put(coords, make_matrix(1))
        cache.clear()

        assert cache.get(coords) is None
        assert cache.stats()["size"] == 0
        assert cache.stats()["hits"] == 0

    def test_overwrite_existing_key(self, cache):
        coords = [(40.7, -74.0), (40.8, -74.1)]
        m1 = make_matrix(2)
        m1[0][1] = 100
        m2 = make_matrix(2)
        m2[0][1] = 200

        cache.put(coords, m1)
        cache.put(coords, m2)  # overwrite

        result = cache.get(coords)
        assert result[0][1] == 200
