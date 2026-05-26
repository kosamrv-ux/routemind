# Contributing to Routemind

Thank you for your interest in contributing. This document explains the development
workflow, code standards, and review process.

## Table of Contents

1. [Development setup](#development-setup)
2. [Project structure](#project-structure)
3. [Making changes](#making-changes)
4. [Testing](#testing)
5. [Code style](#code-style)
6. [Pull request process](#pull-request-process)
7. [Architecture decisions](#architecture-decisions)
8. [Security](#security)

---

## Development setup

### Prerequisites

| Tool | Version | Install |
|---|---|---|
| Elixir | 1.16+ | `asdf install elixir 1.16.3` |
| Erlang | 26.2+ | `asdf install erlang 26.2.5` |
| Node.js | 20 LTS | `asdf install nodejs 20.15.0` |
| Python | 3.11+ | `asdf install python 3.11.9` |
| Docker | 24+ | [docker.com](https://docker.com) |
| PostgreSQL | 15 + PostGIS | via Docker Compose |
| Redis | 7 | via Docker Compose |

### First-time setup

```bash
# Clone the repo
git clone https://github.com/kosamrv-ux/routemind.git
cd routemind

# Start dependencies (Postgres, Redis, pgAdmin)
docker compose up -d postgres redis

# Backend
cd backend
mix deps.get
mix ecto.setup        # creates DB, runs migrations, seeds dev data
mix phx.server        # starts on http://localhost:4000

# Frontend (new terminal)
cd frontend
npm install
npm run dev           # starts on http://localhost:5173

# Optimizer (new terminal)
cd optimizer
python -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"
python -m uvicorn routemind_optimizer.main:app --reload --port 5001
```

### Environment variables

Copy `.env.example` to `.env` in each service directory and fill in values.
Never commit `.env` files — they are in `.gitignore`.

Key variables:

```
# backend/.env
DATABASE_URL=postgres://postgres:postgres@localhost:5432/routemind_dev
REDIS_URL=redis://localhost:6379
SECRET_KEY_BASE=<generate with: mix phx.gen.secret>
GUARDIAN_SECRET_KEY=<generate with: mix guardian.gen.secret>

# optimizer/.env
REDIS_URL=redis://localhost:6379
HERE_API_KEY=<your HERE developer key>
```

---

## Project structure

```
routemind/
├── backend/          Elixir/Phoenix API server
│   ├── lib/routemind/          Domain contexts (routes, vehicles, drivers, …)
│   ├── lib/routemind_web/      Controllers, plugs, channels, router
│   └── priv/repo/migrations/   Ecto migrations (never edit applied migrations)
├── frontend/         React 18 + TypeScript + Vite SPA
│   └── src/
│       ├── api/      API client and query hooks
│       ├── components/  Shared UI components
│       ├── pages/    Top-level route pages
│       ├── hooks/    Custom React hooks
│       └── store/    Zustand global state
├── optimizer/        Python 3.11 VRP solver service
│   └── routemind_optimizer/
│       ├── solver.py     OR-Tools CVRPTW implementation
│       ├── main.py       FastAPI entry point
│       └── distance_cache.py  HERE Maps matrix cache
├── docs/             Architecture docs, ADRs, API specs
│   ├── adrs/         Architecture Decision Records
│   ├── api/          OpenAPI spec, migration guides
│   └── *.md          Deployment, security, disaster recovery
├── infra/            Terraform modules (ECS, RDS, Redis, networking)
└── scripts/          Database maintenance, deploy helpers
```

---

## Making changes

### Branch naming

```
feat/<short-description>    new feature
fix/<short-description>     bug fix
perf/<short-description>    performance improvement
docs/<short-description>    documentation only
chore/<short-description>   build/tooling/deps
```

### Commit messages

We follow [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <short description>

[optional body]

[optional footer: Closes #123]
```

**Types**: `feat`, `fix`, `perf`, `docs`, `chore`, `refactor`, `test`, `ci`

**Scopes**: `api`, `frontend`, `optimizer`, `db`, `gps`, `auth`, `webhooks`, `infra`

Examples:
```
feat(api): add cursor-based pagination to v2 route list
fix(gps): handle Teltonika FMB140 duplicate flush on reconnect
perf(db): add covering index for org_id + status query
```

---

## Testing

### Backend (Elixir)

```bash
cd backend

# Run all tests
mix test

# Run with coverage
mix test --cover

# Run a single file
mix test test/routemind/routes_test.exs

# Run tagged tests only
mix test --only integration
```

Test structure mirrors `lib/`:
- Unit tests in `test/routemind/`
- Controller tests in `test/routemind_web/controllers/`
- Integration tests tagged `@tag :integration` spin up a full Phoenix endpoint

Factories: `ExMachina` — see `test/support/factory.ex`.

### Frontend (TypeScript)

```bash
cd frontend

# Run all tests (Vitest)
npm test

# Watch mode
npm run test:watch

# Coverage
npm run test:coverage
```

Tests live alongside source in `__tests__/` subdirectories.
Component tests use React Testing Library.

### Optimizer (Python)

```bash
cd optimizer
pytest                        # all tests
pytest -k "test_vrp"          # filter
pytest --cov=routemind_optimizer  # coverage
```

### End-to-end

```bash
# Requires all three services running
cd tests
npm run e2e           # Playwright tests against http://localhost:5173
```

---

## Code style

### Elixir

- Formatter: `mix format` (enforced in CI)
- Linter: `mix credo --strict` (CI blocks on any `Refactor` or higher issues)
- Dialyzer: `mix dialyzer` (run locally; CI runs on PRs to main)
- **TenantQuery rule**: any `Repo.all/1` on a tenant-scoped schema must call
  `for_org/2`. Credo custom check enforces this.

### TypeScript / React

- Formatter: Prettier (`npm run format`)
- Linter: ESLint (`npm run lint`) — rules in `.eslintrc.cjs`
- No `any` types in production code; `unknown` + type narrowing required
- Component props must have explicit TypeScript interfaces

### Python

- Formatter: `ruff format`
- Linter: `ruff check`
- Type hints required on all public functions

---

## Pull request process

1. Open a draft PR early for large features (feedback before finishing)
2. Fill in the PR template (summary, test plan, screenshots for UI changes)
3. Ensure all CI checks pass (lint, test, build)
4. Request review from at least one team member
5. Squash commits when merging to `main` unless the commit history is meaningful

**CI checks** (must all pass before merge):
- `mix format --check-formatted`
- `mix credo --strict`
- `mix test --cover` (minimum 80% line coverage)
- `npm run lint && npm run test`
- `ruff check && pytest --cov`
- Docker build for all three services

---

## Architecture decisions

Significant technical decisions are documented as ADRs in `docs/adrs/`.

Before implementing a major change (new external dependency, data model change,
new service boundary), open an ADR PR for discussion.  Use `ADR-NNN.md` with the
next available number.

Template: see `docs/adrs/ADR-001.md` for the format.

---

## Security

- Never commit secrets, API keys, or `.env` files
- SQL injection: all queries use Ecto parameterized queries; no string interpolation
- Auth: all new endpoints must be behind `AuthPipeline` + `OrgScope` unless
  explicitly public (document the exception in the router comment)
- Report security vulnerabilities privately to security@routemind.io —
  do **not** open a public GitHub issue

See `docs/SECURITY.md` for the full security policy.
