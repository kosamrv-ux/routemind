# Changelog

All notable changes to this project will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] — 2026-06-14 — Enterprise GA

### Added
- Multi-tenancy: `organizations` table, `org_id` FK on all tenant-scoped resources, OrgScope plug
- TenantQuery helpers with credo CI lint rule to prevent missing `for_org` calls
- SSO stub: Okta OIDC and Google Workspace OIDC with `/api/v1/auth/sso/authorize` + `/callback`
- Webhook delivery system: subscriptions, HMAC-SHA256 signing, auto-disable after 5 failures
- API key management: bcrypt hashing, scope system, rotation, revocation
- Audit log viewer endpoint with CSV export (admin-only, enterprise plan)
- `/api/v2/` endpoints: cursor-based pagination, embedded vehicle location, async optimize
- OpenAPI 3.1 specification (`docs/api/openapi.yaml`) covering all major endpoints
- v1→v2 migration guide (`docs/api/v1-to-v2-migration.md`)
- HERE Maps integration: geocoding, travel-time matrix, traffic flow
- Stripe webhook handler: subscription lifecycle → org plan sync
- Distance matrix caching in Redis (6h TTL, 65% optimize speedup for repeat routes)
- Organization settings page and API key management UI (React)
- Webhooks management UI with event selector
- ADR-009: Multi-tenancy via shared schema with org_id row-level scoping
- CONTRIBUTING.md, complete API docs, production deployment notes in README

### Fixed
- Division-by-zero in fleet summary for newly-created empty orgs
- 6–7 hour ETA drift for US fleets using wall-clock time-window constraints (timezone normalization)
- CP1252-encoded address strings from legacy Windows import tools (EncodingSanitizer plug)
- ETA countdown panel 1–2 s flicker on WebSocket reconnect (grace-period extrapolation)
- GPS batch rollback from Teltonika FMB140 duplicate flush on reconnect (DedupFilter)
- RouteBuilderPage crash on empty stops array + out-of-bounds drag-drop

### Performance
- 5 covering indexes from pg_stat_statements profiling (p99 routes query −73%)
- HERE Maps distance matrix cached in Redis (cold: 9.4 s → warm: 0.06 s)
- Mapbox GL cluster source replaces DOM-marker-per-vehicle (200-vehicle mobile fix)

### Changed
- OrgScope plug added to authenticated pipeline (all v1 + v2 API routes now org-scoped)
- ErrorHandler centralized: DB pool exhaustion → 503 + Retry-After, optimizer timeout → 202

---

## [0.5.0] — 2026-03-15 — Scale & Security Phase (March–April 2026)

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

## [0.1.0-beta] — 2026-01-20 — Production & Integration Phase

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
