# Changelog

All notable changes to this project will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
