/**
 * GPS Ingest Spike Test — k6 script
 *
 * Simulates the worst-case GPS traffic pattern: all vehicles in a large fleet
 * sending simultaneous bursts when the ELD system reconnects after a network outage.
 *
 * Scenario:
 *   Phase 1 (0–2 min):   20 VUs — normal GPS polling (1 event/s per vehicle)
 *   Phase 2 (2–3 min):  200 VUs — fleet reconnect burst (10× normal traffic)
 *   Phase 3 (3–5 min):   20 VUs — recovery back to baseline
 *
 * Purpose:
 *   - Validate that IngestBatcher handles burst without DB connection exhaustion
 *   - Confirm rate limiter correctly throttles at 1 000 req/min per device
 *   - Verify ECS autoscaling triggers before p99 exceeds 500 ms
 *
 * Expected results:
 *   - During burst: up to 30% of requests hit rate limiter (HTTP 429) — acceptable
 *   - p99 latency < 500 ms during burst (batching absorbs load)
 *   - No DB connection pool exhaustion (pool: 10 × ECS tasks = 30 connections)
 *   - ECS scale-out triggered within 3 minutes of burst start
 */

import http from "k6/http";
import { check, sleep, group } from "k6";
import { Rate, Trend, Counter } from "k6/metrics";
import { randomIntBetween } from "https://jslib.k6.io/k6-utils/1.2.0/index.js";

const p99Latency    = new Trend("gps_p99_latency", true);
const rateLimitHits = new Counter("rate_limit_hits");
const ingestErrors  = new Rate("ingest_error_rate");

export const options = {
  scenarios: {
    gps_spike: {
      executor: "ramping-vus",
      stages: [
        { duration: "2m",  target: 20  },  // normal baseline
        { duration: "1m",  target: 200 },  // burst — fleet reconnect
        { duration: "2m",  target: 20  },  // recovery
      ],
    },
  },
  thresholds: {
    "gps_p99_latency": ["p(99)<500"],       // 500 ms max during burst
    "ingest_error_rate": ["rate<0.05"],     // < 5% errors (429s don't count as errors)
    "http_req_duration": ["p(95)<300"],
  },
};

const BASE_URL   = __ENV.BASE_URL || "https://api-staging.routemind.io";
// Use rotating device tokens to simulate multiple vehicles
const DEVICE_TOKENS = Array.from({ length: 50 }, (_, i) =>
  `device-token-vehicle-${String(i + 1).padStart(3, "0")}`
);

export default function () {
  const deviceToken = DEVICE_TOKENS[(__VU - 1) % DEVICE_TOKENS.length];
  const headers = {
    "Content-Type": "application/json",
    "X-Device-Token": deviceToken,
  };

  group("gps_ingest_burst", () => {
    // Simulate burst: each VU sends 5 events in rapid succession
    const burstSize = __VU > 100 ? 5 : 1;  // during burst phase, fire 5×

    for (let i = 0; i < burstSize; i++) {
      const payload = JSON.stringify({
        vehicle_id: `c1d2e3f4-0000-4000-8000-0000000000${String((__VU % 50) + 1).padStart(2, "0")}`,
        lat: 40.7128 + (Math.random() - 0.5) * 0.5,
        lon: -74.006 + (Math.random() - 0.5) * 0.5,
        speed_kmh: randomIntBetween(0, 100),
        heading_deg: randomIntBetween(0, 359),
        odometer_km: randomIntBetween(10000, 999999),
        occurred_at: new Date(Date.now() - i * 1000).toISOString(),
      });

      const res = http.post(`${BASE_URL}/api/v1/gps/ingest`, payload, {
        headers,
        timeout: "5s",
      });

      p99Latency.add(res.timings.duration);

      if (res.status === 429) {
        rateLimitHits.add(1);
        // Honour Retry-After header
        const retryAfter = parseInt(res.headers["Retry-After"] || "1", 10);
        sleep(Math.min(retryAfter, 5));
        continue;
      }

      const ok = check(res, {
        "gps ingest accepted": (r) => r.status === 200 || r.status === 202,
        "gps ingest < 300 ms": (r) => r.timings.duration < 300,
      });

      if (!ok && res.status !== 429) {
        ingestErrors.add(1);
      } else {
        ingestErrors.add(0);
      }

      sleep(0.05);  // 50 ms between events in burst
    }
  });

  sleep(Math.random() * 0.5);  // 0–500 ms jitter
}
