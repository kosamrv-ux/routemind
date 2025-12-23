"""
Simple in-memory LRU cache for precomputed duration matrices.

Reusing a cached matrix avoids re-running Haversine calculations for the same
set of stops (same coordinates → same distances). Key = SHA-256 of sorted
stop coordinates. Cache is bounded to prevent unbounded memory growth.

Thread-safe via threading.Lock.
"""

import hashlib
import json
import threading
from collections import OrderedDict
from typing import Optional

import numpy as np

_DEFAULT_CAPACITY = 32  # cache at most 32 matrices (~32 × 500² × 8B ≈ 64 MB worst case)


class DurationMatrixCache:
    def __init__(self, capacity: int = _DEFAULT_CAPACITY) -> None:
        self._capacity = capacity
        self._cache: OrderedDict[str, np.ndarray] = OrderedDict()
        self._lock = threading.Lock()
        self._hits = 0
        self._misses = 0

    def _make_key(self, coords: list[tuple[float, float]]) -> str:
        """Deterministic cache key from a list of (lat, lng) tuples."""
        # Sort so that order-independence is maintained for same stop set
        sorted_coords = sorted(coords)
        payload = json.dumps(sorted_coords, separators=(",", ":"))
        return hashlib.sha256(payload.encode()).hexdigest()

    def get(self, coords: list[tuple[float, float]]) -> Optional[np.ndarray]:
        key = self._make_key(coords)
        with self._lock:
            if key in self._cache:
                self._cache.move_to_end(key)
                self._hits += 1
                return self._cache[key]
            self._misses += 1
            return None

    def put(self, coords: list[tuple[float, float]], matrix: np.ndarray) -> None:
        key = self._make_key(coords)
        with self._lock:
            if key in self._cache:
                self._cache.move_to_end(key)
                self._cache[key] = matrix
                return
            self._cache[key] = matrix
            self._cache.move_to_end(key)
            if len(self._cache) > self._capacity:
                self._cache.popitem(last=False)

    def stats(self) -> dict:
        with self._lock:
            total = self._hits + self._misses
            hit_rate = self._hits / total if total else 0.0
            return {
                "size": len(self._cache),
                "capacity": self._capacity,
                "hits": self._hits,
                "misses": self._misses,
                "hit_rate": round(hit_rate, 4),
            }

    def clear(self) -> None:
        with self._lock:
            self._cache.clear()
            self._hits = 0
            self._misses = 0


# Module-level singleton used by solver.py
duration_matrix_cache = DurationMatrixCache()
