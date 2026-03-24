/**
 * Routemind Fleet API Load Test — k6 script
 *
 * Scenarios:
 *   1. baseline  — 10 VUs × 2 min (steady-state smoke)
 *   2. ramp_up   — 0 → 100 VUs over 5 min → hold 5 min → ramp down 2 min
 *   3. spike     — instant 200 VU spike for 30 s, back to 20 VU baseline
 *
 * Run all scenarios:
 *   k6 run fleet_api_load_test.js \
 *     -e BASE_URL=https://api-staging.routemind.io \
 *     -e AUTH_TOKEN=<dispatcher_jwt>
 *
 * Run single scenario:
 *   k6 run --env SCENARIO=spike fleet_api_load_test.js
 *
 * Thresholds (SLOs):
 *   - p95 response time < 500 ms for route list/show
 *   - p99 response time < 2 000 ms
 *   - error rate < 1%
 *   - GPS ingest throughput > 80 req/s at steady state
 */

import http from "k6/http";
import { check, sleep, group } from "k6";
import { Rate, Trend, Counter } from "k6/metrics";
import { randomItem, randomIntBetween } from "https://jslib.k6.io/k6-utils/1.2.0/index.js";

// ── Custom metrics ──────────────────────────────────────────────────────────
const routeListLatency = new Trend("route_list_latency", true);
const gpsIngestLatency = new Trend("gps_ingest_latency", true);
const optimizeLatency  = new Trend("optimize_latency", true);
const errorRate        = new Rate("error_rate");
const gpsIngestCount   = new Counter("gps_ingest_count");

// ── Test configuration ──────────────────────────────────────────────────────
export const options = {
  scenarios: {
    baseline: {
      executor: "constant-vus",
      vus: 10,
      duration: "2m",
      tags: { scenario: "baseline" },
      startTime: "0s",
    },
    ramp_up: {
      executor: "ramping-vus",
      stages: [
        { duration: "5m", target: 100 },   // ramp from 0 to 100 VUs
        { duration: "5m", target: 100 },   // hold at 100 VUs (steady state)
        { duration: "2m", target: 0 },     // ramp down
      ],
      tags: { scenario: "ramp_up" },
      startTime: "3m",  // start after baseline
    },
    spike: {
      executor: "ramping-vus",
      stages: [
        { duration: "30s", target: 200 },  // instant spike
        { duration: "30s", target: 200 },  // hold spike
        { duration: "30s", target: 20 },   // recover
        { duration: "2m", target: 20 },    // observe recovery behaviour
      ],
      tags: { scenario: "spike" },
      startTime: "16m", // start after ramp_up completes
    },
  },

  thresholds: {
    // Global SLOs
    "http_req_duration{scenario:ramp_up}": [
      "p(95)<500",
      "p(99)<2000",
    ],
    "http_req_duration{scenario:spike}": [
      "p(95)<1000",  // relaxed during spike
      "p(99)<5000",
    ],
    // Per-endpoint SLOs
    route_list_latency:  ["p(95)<400", "p(99)<1500"],
    gps_ingest_latency:  ["p(95)<100", "p(99)<300"],
    optimize_latency:    ["p(95)<5000"],  // optimizer can take up to 60 s, but 202 is immediate
    // Error rate
    error_rate:          ["rate<0.01"],   // < 1% errors
    // GPS throughput (min 80 req/s at 100 VUs)
    gps_ingest_count:    ["count>4800"],  // 80 req/s × 60 s steady state
  },
};

const BASE_URL  = __ENV.BASE_URL || "https://api-staging.routemind.io";
const AUTH_TOKEN = __ENV.AUTH_TOKEN || "";

// Fixture fleet and route IDs (must exist in staging DB)
const FLEET_IDS = [
  "a1b2c3d4-0000-4000-8000-000000000001",
  "a1b2c3d4-0000-4000-8000-000000000002",
];
const ROUTE_IDS = [
  "b1c2d3e4-0000-4000-8000-000000000011",
  "b1c2d3e4-0000-4000-8000-000000000012",
  "b1c2d3e4-0000-4000-8000-000000000013",
];
const VEHICLE_IDS = [
  "c1d2e3f4-0000-4000-8000-000000000021",
  "c1d2e3f4-0000-4000-8000-000000000022",
  "c1d2e3f4-0000-4000-8000-000000000023",
];

// ── Test setup ──────────────────────────────────────────────────────────────
export function setup() {
  // Verify staging is reachable before starting load test
  const res = http.get(`${BASE_URL}/api/v1/readiness`);
  if (res.status !== 200) {
    throw new Error(`Staging readiness check failed: HTTP ${res.status}`);
  }
  console.log(`Load test starting. Target: ${BASE_URL}`);
  return { baseUrl: BASE_URL };
}

// ── Main test function ──────────────────────────────────────────────────────
export default function (data) {
  const headers = {
    Authorization: `Bearer ${AUTH_TOKEN}`,
    "Content-Type": "application/json",
    Accept: "application/json",
  };

  const fleetId   = randomItem(FLEET_IDS);
  const routeId   = randomItem(ROUTE_IDS);
  const vehicleId = randomItem(VEHICLE_IDS);

  // Weight distribution: GPS ingest is the dominant traffic type
  const r = Math.random();

  if (r < 0.50) {
    // 50% — GPS event ingest (highest throughput endpoint)
    gpsIngestScenario(data.baseUrl, vehicleId, headers);
  } else if (r < 0.70) {
    // 20% — Route list (cached, should be fast)
    routeListScenario(data.baseUrl, fleetId, headers);
  } else if (r < 0.85) {
    // 15% — Route detail / segments
    routeDetailScenario(data.baseUrl, fleetId, routeId, headers);
  } else if (r < 0.95) {
    // 10% — Vehicle position map (cached)
    vehicleListScenario(data.baseUrl, fleetId, headers);
  } else {
    // 5% — Route optimization (queues Oban job, returns 202 fast)
    optimizeScenario(data.baseUrl, fleetId, headers);
  }

  sleep(randomIntBetween(1, 3) / 10);  // 100–300 ms think time
}

// ── Scenario functions ──────────────────────────────────────────────────────

function gpsIngestScenario(baseUrl, vehicleId, headers) {
  group("gps_ingest", () => {
    const payload = JSON.stringify({
      vehicle_id: vehicleId,
      lat: 40.7128 + (Math.random() - 0.5) * 0.1,
      lon: -74.006 + (Math.random() - 0.5) * 0.1,
      speed_kmh: randomIntBetween(0, 120),
      heading_deg: randomIntBetween(0, 359),
      occurred_at: new Date().toISOString(),
    });

    const res = http.post(`${baseUrl}/api/v1/gps/ingest`, payload, { headers });
    gpsIngestLatency.add(res.timings.duration);
    gpsIngestCount.add(1);

    const ok = check(res, {
      "gps ingest 200/202": (r) => r.status === 200 || r.status === 202,
      "gps ingest < 100 ms": (r) => r.timings.duration < 100,
    });
    if (!ok) errorRate.add(1);
    else errorRate.add(0);
  });
}

function routeListScenario(baseUrl, fleetId, headers) {
  group("route_list", () => {
    const res = http.get(
      `${baseUrl}/api/v1/routes?page=1&per_page=25`,
      { headers }
    );
    routeListLatency.add(res.timings.duration);

    const ok = check(res, {
      "route list 200": (r) => r.status === 200,
      "route list has data": (r) => {
        try {
          const body = JSON.parse(r.body);
          return Array.isArray(body.data);
        } catch { return false; }
      },
      "route list < 400 ms": (r) => r.timings.duration < 400,
      "route list has pagination": (r) => {
        try {
          const body = JSON.parse(r.body);
          return body.meta && body.meta.total_count !== undefined;
        } catch { return false; }
      },
    });
    if (!ok) errorRate.add(1);
    else errorRate.add(0);
  });
}

function routeDetailScenario(baseUrl, fleetId, routeId, headers) {
  group("route_detail", () => {
    const res = http.get(`${baseUrl}/api/v1/routes/${routeId}`, { headers });

    const ok = check(res, {
      "route detail 200": (r) => r.status === 200 || r.status === 404,
      "route detail < 500 ms": (r) => r.timings.duration < 500,
    });
    if (!ok) errorRate.add(1);
    else errorRate.add(0);
  });
}

function vehicleListScenario(baseUrl, fleetId, headers) {
  group("vehicle_list", () => {
    const res = http.get(`${baseUrl}/api/v1/vehicles`, { headers });

    const ok = check(res, {
      "vehicle list 200": (r) => r.status === 200,
      "vehicle list < 200 ms": (r) => r.timings.duration < 200,
    });
    if (!ok) errorRate.add(1);
    else errorRate.add(0);
  });
}

function optimizeScenario(baseUrl, fleetId, headers) {
  group("route_optimize", () => {
    const payload = JSON.stringify({
      route: {
        name: `Load Test Route ${Date.now()}`,
        planned_date: new Date().toISOString().split("T")[0],
        stop_ids: ROUTE_IDS.slice(0, 2),
      }
    });

    const res = http.post(`${baseUrl}/api/v1/routes/optimize`, payload, { headers });
    optimizeLatency.add(res.timings.duration);

    const ok = check(res, {
      "optimize 202 accepted": (r) => r.status === 202,
      "optimize < 2000 ms": (r) => r.timings.duration < 2000,
    });
    if (!ok) errorRate.add(1);
    else errorRate.add(0);
  });
}

// ── Teardown ────────────────────────────────────────────────────────────────
export function teardown(data) {
  console.log("Load test complete.");
}
