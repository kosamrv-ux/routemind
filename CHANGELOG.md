# Changelog

All notable changes to this project will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased] — Scale & Security Phase (March–April 2026)

### Added
- Redis caching layer (Cache + KeyBuilder) with fleet-namespaced keys and telemetry
- CacheWarmer GenServer for proactive cache warming (prevents thundering-herd)
- GPS IngestBatcher: ETS-buffered batch INSERTs (500 ms flush, 50 rows avg per batch)
- AnalyticsCache: 5-minute TTL cache for expensive PostGIS aggregation queries
- SecurityHeaders plug: CSP, HSTS 1yr, X-Frame-Options, Permissions-Policy
- CORS plug with per-environment explicit origin allowlist (no wildcards)
- InputValidator: UUID v4, coordinate bounds, string length, null-byte checks
- AuditLogger: dual-write (Logger + PostgreSQL) for sensitive operations
- PreventSQLInjection plug: pattern-based probe detection + AuditLogger event
- Terraform modules: compute (ECS+ALB+ECR), database (RDS pg15+PostGIS), cache (Redis7)
- GitHub Actions deploy.yml: OIDC auth, staging auto-deploy, production blue/green
- k6 load tests: fleet API (ramp-up + spike), GPS ingest burst scenario
- FleetService: extracted fleet summary aggregation from controller + KPI worker
- Oban Lifeline plugin (5 min orphan rescue) + DeadLetterSweepWorker (15 min cron)
- `routes.archived_at` soft-delete, `routes.optimization_error_count`, `vehicles.vehicle_type`
- docs/DEPLOYMENT.md, docs/SECURITY.md, docs/DISASTER_RECOVERY.md

### Changed
- RateLimit plug: 5 buckets (GPS/optimize/API/auth_ip/auth_credential), RFC 6585 headers
- OptimizeRouteWorker: max_attempts 3→5, 90 s timeout, unique constraint (120 s)
- Oban queues: Pruner 7-day retention, added gps_ingest queue, eta_recalc limit 10→20
- TokenStore: rm:v1 namespace, :redix_pool (pooled), refresh TTL 14→30 days
- Dependency bumps: phoenix 1.7.14→1.7.21, bandit 1.5→1.6, oban 2.18→2.19, sentry 10.6→10.8

### Fixed
- N+1 GPS position queries in vehicle list endpoint (LEFT JOIN LATERAL → 1 query)
- 8 missing DB indexes (CONCURRENT): routes fleet+status, gps_events vehicle+time,
  route_segments status partial, geofences GIST, audit_logs actor+time

---

## [Unreleased] — Previous Phase

### Added
- Fleet channel presence tracking for dispatchers (Phoenix Presence)
- Rate limiting plug: token-bucket via Redis for GPS ingest and optimizer endpoints
- Device token registration and revocation API (`POST /api/v1/devices`)
- Webhook delivery worker (Oban queue) with HMAC-SHA256 payload signing
- Fleet management controller (`GET/PATCH /api/v1/fleet`)
- JSON view modules for all API resources (vehicle, route, driver, stop, fleet, auth, analytics)
- Production multi-stage Dockerfiles for all three services
- nginx reverse proxy config for SPA + API + WebSocket proxying
- Production docker-compose with resource limits and health checks
- Zero-downtime deploy script
- OR-Tools optimizer Prometheus metrics with Timer context manager
- ETA timeline component and performance chart (Recharts)
- Analytics page with driver rankings and 14-day trend chart
- Driver detail page with shift start/end controls
- `webhook_deliveries` and `device_registrations` database tables

### Changed
- Oban queues tuned for production throughput (eta_recalc: 20 workers)

---

## [0.1.0] — 2025-11-06

### Added
- Project scaffold: Elixir 1.16 / Phoenix 1.7 backend, React 18 / Vite frontend, Python 3.11 optimizer
- PostgreSQL 15 + PostGIS 3.4 schema with all core tables and indexes
- OR-Tools CVRPTW solver with time-window and capacity dimensions
- Real-time GPS ingest pipeline with VehicleProcess GenServer per vehicle
- Phoenix Channel (`fleet:<fleet_id>`) for live dispatcher WebSocket feed
- Guardian JWT authentication with fleet-scoped claims
- Oban job queue for async route optimization and ETA recalculation
- PostGIS KNN nearest-vehicle query via `<->` operator
- Architecture Decision Records: Elixir, PostGIS, OR-Tools
- RFC-001 (database schema), RFC-002 (API design)
- GitHub Actions CI: lint + test for all three services
- Docker Compose development environment
- ExMachina test factories for all domain entities
