# RouteMind — System Architecture

## Overview

RouteMind is a distributed logistics platform built around three core concerns:

1. **Route planning** — computationally expensive VRP optimization delegated to a Python service
2. **Real-time fleet state** — GPS event ingestion and live vehicle tracking via Elixir GenServers
3. **Analytics and operations** — PostGIS geospatial queries serving the management dashboard

The architecture favors operational simplicity in the critical path (GPS ingest → state update → broadcast) and isolates the expensive optimization work behind an async job queue.

---

## System Diagram

```
                               ┌──────────────────────────────────────┐
                               │            External Systems           │
                               │   GPS devices  TMS  Driver apps       │
                               └──────────┬──────────────┬────────────┘
                                          │              │
                               ┌──────────▼──────────────▼────────────┐
                               │             AWS Load Balancer          │
                               │            (HTTPS termination)         │
                               └──────────────────┬─────────────────────┘
                                                  │
                    ┌─────────────────────────────▼──────────────────────────────┐
                    │                    Phoenix API Cluster                       │
                    │                 (2–4 ECS tasks, auto-scaled)                │
                    │                                                              │
                    │   ┌─────────────────┐   ┌──────────────────────────────┐   │
                    │   │  REST Endpoints  │   │    Phoenix Channels (WSS)     │   │
                    │   │  /api/v1/*       │   │    /socket/fleet              │   │
                    │   │  Guardian JWT    │   │    fleet:<id> topic           │   │
                    │   └────────┬────────┘   └──────────────┬───────────────┘   │
                    │            │                            │                    │
                    │   ┌────────▼────────────────────────────▼────────────────┐  │
                    │   │                 Domain Contexts                       │  │
                    │   │  Routemind.Fleets  .Routes  .Drivers  .GPS           │  │
                    │   └────────┬──────────────────────────┬──────────────────┘  │
                    │            │                          │                      │
                    │   ┌────────▼────────┐    ┌───────────▼───────────────────┐  │
                    │   │  Ecto Repo      │    │   FleetRegistry (GenServer)    │  │
                    │   │  (PostgreSQL)   │    │   VehicleProcess (per vehicle) │  │
                    │   └─────────────────┘    └───────────────────────────────┘  │
                    └───────────────────────────────────┬────────────────────────┘
                                                        │
                    ┌───────────────────────────────────▼────────────────────────┐
                    │                         Oban Job Queue                      │
                    │    optimize_route   recalculate_eta   deliver_webhook        │
                    └──────────────────┬──────────────────────────────────────────┘
                                       │
                    ┌──────────────────▼──────────────────────────────────────────┐
                    │                   PostgreSQL 15 + PostGIS                    │
                    │                  (AWS RDS Multi-AZ)                          │
                    │                                                              │
                    │  fleets           vehicles         drivers                   │
                    │  routes           route_segments   stops                     │
                    │  gps_events       eta_predictions  shift_logs                │
                    └──────────────────────────────────────────────────────────────┘

                    ┌──────────────┐    ┌───────────────────────────────────────┐
                    │   Redis 7    │    │      Python Optimization Service        │
                    │ PubSub bus   │    │      FastAPI + OR-Tools                 │
                    │ session cache│    │      POST /optimize → VRP solution      │
                    └──────────────┘    └───────────────────────────────────────┘

                    ┌──────────────────────────────────────────────────────────────┐
                    │              React SPA (served from S3 + CloudFront)          │
                    │  Mapbox GL JS  ·  TanStack Query  ·  Phoenix WebSocket       │
                    └──────────────────────────────────────────────────────────────┘
```

---

## Component Responsibilities

### Phoenix API Layer

The Phoenix application is the single entry point for all clients. It handles:

- **Authentication** — Guardian issues HMAC-signed JWTs. Refresh tokens stored in Redis with TTL. Token revocation via Redis blocklist.
- **REST API** — Standard CRUD for fleet configuration, driver management, stop management. All responses are JSON:API–compatible.
- **WebSocket channels** — `FleetChannel` joins a fleet topic and pushes `vehicle_moved`, `eta_updated`, `route_completed`, and `driver_alert` events in real time.
- **GPS ingest** — `POST /api/v1/gps/events` accepts batched events from device SDKs (up to 500 events/batch). Events are validated, written to `gps_events`, and dispatched to the `FleetRegistry`.

### Fleet Registry (GenServer Supervision Tree)

```
FleetSupervisor
└── FleetRegistry (Registry)
    └── VehicleProcess (one per active vehicle)
        ├── holds: last_position, current_route_id, heading, speed, status
        ├── handles: {:gps_event, event}, {:get_state}, {:assign_route, route_id}
        └── broadcasts: PubSub "fleet:<fleet_id>" on state change
```

`VehicleProcess` is started on first GPS event and terminated after a configurable idle timeout (default: 4 hours). State is recoverable from `gps_events` on restart.

### Domain Contexts

| Context | Responsibility |
|---------|---------------|
| `Routemind.Fleets` | Fleet + vehicle CRUD, capacity/config management |
| `Routemind.Routes` | Route lifecycle: draft → optimizing → dispatched → in_progress → completed |
| `Routemind.Drivers` | Driver profiles, shift management, HOS compliance checks |
| `Routemind.GPS` | GPS event ingestion, track queries, geofence evaluation |
| `Routemind.Optimization` | Builds VRP problem payloads, submits to optimizer, parses solutions |
| `Routemind.ETA` | ETA recalculation job, segment progress tracking |
| `Routemind.Webhooks` | Outbound webhook delivery via Oban with retry/backoff |

### Python Optimization Service

A FastAPI service that exposes a single primary endpoint: `POST /optimize`. It receives a serialized VRP problem (fleet capacity, stop coordinates, time windows, distance matrix) and returns an ordered list of routes via OR-Tools `RoutingModel`.

The optimizer is stateless — each request is fully self-contained. Elixir calls it synchronously within an Oban job so the Phoenix process is never blocked.

### PostgreSQL + PostGIS

PostGIS provides the `geometry` and `geography` column types used for:

- `vehicles.last_position` — `geometry(Point, 4326)` indexed with GIST for nearest-vehicle queries
- `stops.location` — `geometry(Point, 4326)`
- `route_segments.geometry` — `geometry(LineString, 4326)` for rendered paths
- `gps_events.position` — `geometry(Point, 4326)` for historical track queries

Key geospatial queries:
- Nearest available driver: `ORDER BY ST_Distance(v.last_position::geography, ST_SetSRID(ST_MakePoint($1,$2),4326)::geography) LIMIT 5`
- Service area polygon: `ST_ConvexHull(ST_Collect(s.location))` per route
- Speed/movement analytics: `ST_Length(ST_MakeLine(position ORDER BY recorded_at)::geography)` per trip

---

## Data Flow

### GPS Event Ingestion

```
Device SDK
  → POST /api/v1/gps/events (batch, authenticated device token)
  → GpsController.ingest/2
    → GPS.validate_batch/1
    → GPS.insert_events/1 (bulk insert, no individual callbacks)
    → Enum.each(events, &FleetRegistry.dispatch_event/1)
      → VehicleProcess.handle_cast({:gps_event, event})
        → update internal state
        → broadcast PubSub "fleet:<fleet_id>" {:vehicle_moved, payload}
          → FleetChannel.handle_info → push to connected browsers
        → if off-route: enqueue Oban EtaRecalculationJob
```

### Route Optimization Flow

```
Dispatcher submits stops via UI
  → POST /api/v1/routes/optimize
  → RoutesController.optimize/2
    → Routes.create_draft_route/1
    → Oban.insert(OptimizeRouteJob, %{route_id: id})
    → 202 Accepted with route_id

OptimizeRouteJob (async)
  → Routes.build_vrp_payload/1
  → Optimization.solve/1
    → HTTP POST optimizer service
    → parse OR-Tools solution
  → Routes.apply_solution/2 (upsert route_segments, update ETAs)
  → Routes.mark_ready/1
  → broadcast PubSub "fleet:<fleet_id>" {:route_optimized, route_id}
```

---

## Scaling Notes

### Horizontal scaling of Phoenix nodes

Phoenix PubSub is configured with the Redis adapter (`phoenix_pubsub_redis`), so broadcasts from any node reach all connected WebSocket clients regardless of which node they're connected to.

Fleet Registry uses Elixir's distributed `Registry` — in production this requires either a single-node registry process (current approach, adequate for <10k vehicles) or migration to Horde for distributed process registry.

### GPS event throughput

At 10,000 active vehicles sending events every 10 seconds, the ingest rate is ~1,000 events/second. The current design handles this comfortably on a single Phoenix node (Elixir's async message passing is highly efficient). The `gps_events` table uses time-based partitioning (monthly) to keep index sizes manageable.

### Optimization service scaling

The Python optimizer is CPU-bound per request. Each OR-Tools solve blocks a worker process. FastAPI is run with Gunicorn (multiple workers) behind a load balancer, and Elixir uses a connection pool (via Tesla middleware) capped at 10 concurrent optimize requests. Large VRP problems (>200 stops) are chunked by the Elixir layer before submission.

### Database connection pooling

Ecto's `DBConnection` pool is sized per Phoenix node. In production, PgBouncer sits in front of RDS to handle connection multiplexing across ECS tasks.
