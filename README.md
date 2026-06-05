# RouteMind

![CI](https://github.com/kosamrv-ux/routemind/workflows/CI/badge.svg)
![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Elixir](https://img.shields.io/badge/elixir-1.16-purple.svg)
![Phoenix](https://img.shields.io/badge/phoenix-1.7-orange.svg)
![React](https://img.shields.io/badge/react-18-blue.svg)

Logistics route optimization and real-time fleet tracking platform. RouteMind combines a vehicle routing problem (VRP) solver with live GPS telemetry, ETA prediction, and geospatial analytics to help logistics operations move smarter.

---

## Features

- **Route optimization** — OR-Tools VRP solver handles multi-depot, time-windowed, capacity-constrained routing
- **Real-time fleet tracking** — GenServer-backed registry streams GPS events to connected clients via Phoenix channels
- **ETA prediction** — per-segment ETA model updated continuously as drivers deviate from planned routes
- **Driver management** — shift scheduling, HOS compliance tracking, performance metrics
- **Geospatial analytics** — PostGIS-powered nearest-driver lookup, service-area polygons, heatmaps
- **Live map dashboard** — Mapbox GL JS renders vehicles, routes, stops, and ETA rings in real time
- **Role-based access** — fleet managers, dispatchers, and drivers each see scoped views
- **Webhook integrations** — outbound events for TMS/WMS systems via configurable webhooks

---

## Architecture

```
┌──────────────────────────────────────────────────────────────────┐
│                         Clients                                  │
│   Browser (React + Mapbox GL)     Mobile (future)                │
└────────────────────┬─────────────────────────────────────────────┘
                     │ HTTPS / WSS
┌────────────────────▼─────────────────────────────────────────────┐
│                   Phoenix API + Channels                          │
│   REST /api/v1/*          WS /socket/fleet                       │
│   Guardian JWT auth       Phoenix PubSub (Redis adapter)         │
└───────┬─────────────────────────────┬────────────────────────────┘
        │                             │
┌───────▼──────────┐       ┌──────────▼──────────┐
│  Elixir Contexts │       │   GenServer Fleet    │
│  Fleets          │       │   Registry           │
│  Routes          │       │   (per-vehicle state)│
│  Drivers         │       └──────────┬───────────┘
│  Stops           │                  │ GPS events
└───────┬──────────┘       ┌──────────▼───────────┐
        │                  │   Oban Job Queue      │
        │                  │   ETA recalculation   │
        │                  │   Webhook delivery    │
┌───────▼──────────────────▼───────────────────────┐
│              PostgreSQL 15 + PostGIS              │
│   fleets  vehicles  drivers  routes  stops        │
│   route_segments  gps_events  eta_predictions     │
└──────────────────────────────────────────────────┘
        │
┌───────▼──────────────────────────────────────────┐
│         Python Optimization Service               │
│   OR-Tools VRP solver (HTTP /optimize)            │
│   Invoked by Elixir via Tesla HTTP client         │
└──────────────────────────────────────────────────┘
        │                  │
┌───────▼──────┐  ┌────────▼──────────┐
│    Redis 7   │  │   AWS SQS/        │
│  PubSub      │  │   EventBridge     │
│  cache/state │  │   (prod events)   │
└──────────────┘  └───────────────────┘
```

---

## Local Development Setup

### Prerequisites

| Tool | Version | Install |
|------|---------|---------|
| Docker Desktop | 4.x+ | [docs.docker.com](https://docs.docker.com/get-docker/) |
| Elixir | 1.16 | `asdf install elixir 1.16` |
| Erlang/OTP | 26 | `asdf install erlang 26.2.5` |
| Node.js | 20 LTS | `asdf install nodejs 20.18.0` |
| Python | 3.11 | `asdf install python 3.11.10` |

### Quick Start

```bash
# Clone the repo
git clone https://github.com/kosamrv-ux/routemind.git
cd routemind

# Copy environment file
cp .env.example .env
# Edit .env and fill in Mapbox token and any overrides

# Start the full dev stack (db, redis, backend, frontend, optimizer)
make dev

# In a second terminal — run database migrations and seed data
make migrate
make seed
```

The dashboard will be available at **http://localhost:5173**
The API is at **http://localhost:4000/api/v1**

### Running Services Individually

```bash
# Just infra (postgres + redis)
docker compose up -d db cache

# Backend only
make backend

# Frontend only
make frontend

# Python optimizer only
make optimizer
```

### Running Tests

```bash
# All tests
make test

# Backend only
make test-backend

# Frontend only
make test-frontend
```

---

## Docker Compose Services

| Service | Image | Port | Description |
|---------|-------|------|-------------|
| `db` | postgres:15-alpine | 5432 | PostgreSQL with PostGIS extension |
| `cache` | redis:7-alpine | 6379 | Redis for PubSub and session cache |
| `backend` | (local build) | 4000 | Phoenix API server |
| `frontend` | (local build) | 5173 | Vite dev server |
| `optimizer` | (local build) | 8000 | Python OR-Tools service |

---

## Environment Variables

See `.env.example` for the full annotated list. Key variables:

| Variable | Description |
|----------|-------------|
| `DATABASE_URL` | PostgreSQL connection string with PostGIS enabled |
| `REDIS_URL` | Redis connection URL |
| `SECRET_KEY_BASE` | Phoenix secret key (generate with `mix phx.gen.secret`) |
| `GUARDIAN_SECRET` | JWT signing secret for Guardian |
| `MAPBOX_TOKEN` | Mapbox public token for map rendering |
| `OPTIMIZER_URL` | Base URL for the Python optimization service |
| `AWS_REGION` | AWS region for SQS/EventBridge (prod only) |
| `WEBHOOK_SIGNING_SECRET` | HMAC secret for outbound webhook payloads |

---

## Production Deployment

Routemind v1.0.0 is production-ready.  The recommended deployment is AWS ECS
Fargate + RDS PostgreSQL 15 + ElastiCache Redis 7.  See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)
for the full runbook.

### Quick-start production checklist

- [ ] Set `SECRET_KEY_BASE`, `GUARDIAN_SECRET`, `DATABASE_URL`, `REDIS_URL`
- [ ] Set `HERE_API_KEY` for geocoding and distance matrix
- [ ] Set `STRIPE_WEBHOOK_SECRET` if using Stripe billing integration
- [ ] Set `OKTA_CLIENT_ID`/`OKTA_CLIENT_SECRET` or `GOOGLE_OAUTH_CLIENT_ID` for SSO
- [ ] Run `mix ecto.migrate` before promoting a new release
- [ ] Configure `BASE_URL` for SSO callback URL generation
- [ ] Set `ECTO_POOL_SIZE=20` on production ECS tasks (matched to vCPU count)

### Monitoring

- Phoenix LiveDashboard: available at `/dashboard` (dev only)
- Prometheus metrics: `/metrics` (scraped by CloudWatch agent in ECS)
- Sentry error tracking: set `SENTRY_DSN`
- PagerDuty alerting: set `PAGERDUTY_ROUTING_KEY`

### Infrastructure

Terraform modules live in `infra/`:

```bash
cd infra
terraform init
terraform workspace select staging
terraform apply
```

See [docs/DISASTER_RECOVERY.md](docs/DISASTER_RECOVERY.md) for RTO/RPO targets
and failover runbooks.

---

## API Overview

Authentication: Bearer JWT (user sessions) or `X-API-Key` header (machine-to-machine).
Full API reference: [docs/API.md](docs/API.md) · OpenAPI spec: [docs/api/openapi.yaml](docs/api/openapi.yaml)

### API versions

| Version | Base path | Status |
|---|---|---|
| v2 | `/api/v2/` | Current — all new features |
| v1 | `/api/v1/` | Maintained — sunset 2027-01-01 |

Migration guide: [docs/api/v1-to-v2-migration.md](docs/api/v1-to-v2-migration.md)

### Authentication
```
POST /api/v1/auth/login
POST /api/v1/auth/refresh
DELETE /api/v1/auth/logout
```

### Fleets & Vehicles
```
GET    /api/v1/fleets
POST   /api/v1/fleets
GET    /api/v1/fleets/:id
PATCH  /api/v1/fleets/:id
GET    /api/v1/fleets/:fleet_id/vehicles
POST   /api/v1/fleets/:fleet_id/vehicles
```

### Routes & Optimization
```
POST   /api/v1/routes/optimize        # Submit VRP optimization job
GET    /api/v1/routes/:id
PATCH  /api/v1/routes/:id/dispatch
POST   /api/v1/routes/:id/complete
```

### Drivers
```
GET    /api/v1/drivers
POST   /api/v1/drivers
GET    /api/v1/drivers/:id
GET    /api/v1/drivers/:id/shifts
GET    /api/v1/drivers/:id/performance
```

### GPS & Telemetry
```
POST   /api/v1/gps/events             # Ingest GPS event batch (device → API)
GET    /api/v1/vehicles/:id/location  # Latest location
GET    /api/v1/vehicles/:id/track     # Historical track (time range)
```

### WebSocket
```
ws://host/socket/fleet
  Channel: fleet:<fleet_id>
    push: vehicle_moved, eta_updated, route_completed, driver_alert
```

---

## Project Structure

```
routemind/
├── backend/              # Elixir Phoenix application
│   ├── config/           # env configs
│   ├── lib/
│   │   ├── routemind/    # domain contexts (Fleets, Routes, Drivers, GPS)
│   │   └── routemind_web/ # controllers, channels, router
│   ├── priv/
│   │   └── repo/migrations/
│   └── test/
├── frontend/             # React + TypeScript SPA
│   ├── src/
│   │   ├── api/          # typed API clients
│   │   ├── components/   # reusable UI components
│   │   ├── pages/        # route-level page components
│   │   └── store/        # Zustand global state
│   └── public/
├── optimizer/            # Python OR-Tools VRP service
│   ├── app/
│   └── tests/
├── docs/
│   ├── ARCHITECTURE.md
│   ├── adrs/             # Architecture Decision Records
│   └── rfcs/             # Request for Comments / design docs
├── scripts/              # Setup, seed, and utility scripts
├── .github/workflows/    # CI/CD pipelines
├── docker-compose.yml
├── Makefile
└── .env.example
```

---

## Contributing

See [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) for the full guide including
dev setup, branch naming, commit conventions, testing, and the pull request process.

---

## License

MIT — see [LICENSE](LICENSE).
