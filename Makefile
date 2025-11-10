.PHONY: dev down backend frontend optimizer test test-backend test-frontend \
        migrate rollback seed reset-db build lint format help

SHELL := /bin/bash
DOCKER_COMPOSE := docker compose
BACKEND_DIR := ./backend
FRONTEND_DIR := ./frontend
OPTIMIZER_DIR := ./optimizer

# ── Development ─────────────────────────────────────────────────────────────

## dev: Start the full development stack (all services)
dev:
	$(DOCKER_COMPOSE) up --build

## dev-detached: Start the full stack in the background
dev-detached:
	$(DOCKER_COMPOSE) up --build -d

## down: Stop all services and remove containers
down:
	$(DOCKER_COMPOSE) down

## down-volumes: Stop all services and remove volumes (DESTRUCTIVE)
down-volumes:
	$(DOCKER_COMPOSE) down -v

## infra: Start only infrastructure services (db + cache)
infra:
	$(DOCKER_COMPOSE) up -d db cache

## backend: Run the Phoenix backend locally (outside Docker)
backend:
	cd $(BACKEND_DIR) && mix phx.server

## frontend: Run the Vite frontend locally (outside Docker)
frontend:
	cd $(FRONTEND_DIR) && npm run dev

## optimizer: Run the Python optimizer locally (outside Docker)
optimizer:
	cd $(OPTIMIZER_DIR) && uvicorn app.main:app --reload --port 8000

# ── Database ─────────────────────────────────────────────────────────────────

## migrate: Run pending Ecto migrations
migrate:
	cd $(BACKEND_DIR) && mix ecto.migrate

## rollback: Roll back the last Ecto migration
rollback:
	cd $(BACKEND_DIR) && mix ecto.rollback

## create-db: Create the development database
create-db:
	cd $(BACKEND_DIR) && mix ecto.create

## reset-db: Drop, recreate, migrate, and seed the development database (DESTRUCTIVE)
reset-db:
	cd $(BACKEND_DIR) && mix ecto.reset && mix run priv/repo/seeds.exs

## seed: Load development seed data into the database
seed:
	cd $(BACKEND_DIR) && mix run priv/repo/seeds.exs

## psql: Open a psql shell to the development database
psql:
	$(DOCKER_COMPOSE) exec db psql -U routemind routemind_dev

# ── Testing ──────────────────────────────────────────────────────────────────

## test: Run all tests (backend + frontend)
test: test-backend test-frontend

## test-backend: Run Elixir ExUnit tests
test-backend:
	cd $(BACKEND_DIR) && mix test

## test-backend-watch: Run Elixir tests in watch mode
test-backend-watch:
	cd $(BACKEND_DIR) && mix test.watch

## test-frontend: Run Vitest tests
test-frontend:
	cd $(FRONTEND_DIR) && npm run test

## test-optimizer: Run Python pytest suite
test-optimizer:
	cd $(OPTIMIZER_DIR) && python -m pytest

## test-coverage: Run backend tests with coverage report
test-coverage:
	cd $(BACKEND_DIR) && mix coveralls.html

# ── Code Quality ─────────────────────────────────────────────────────────────

## lint: Run all linters
lint: lint-backend lint-frontend lint-optimizer

## lint-backend: Run Credo and check Elixir formatting
lint-backend:
	cd $(BACKEND_DIR) && mix credo --strict && mix format --check-formatted

## lint-frontend: Run ESLint on TypeScript source
lint-frontend:
	cd $(FRONTEND_DIR) && npm run lint

## lint-optimizer: Run Ruff on Python source
lint-optimizer:
	cd $(OPTIMIZER_DIR) && ruff check .

## format: Auto-format all source code
format: format-backend format-frontend format-optimizer

## format-backend: Format Elixir code with mix format
format-backend:
	cd $(BACKEND_DIR) && mix format

## format-frontend: Format TypeScript code with Prettier
format-frontend:
	cd $(FRONTEND_DIR) && npm run format

## format-optimizer: Format Python code with Black
format-optimizer:
	cd $(OPTIMIZER_DIR) && black .

# ── Build ────────────────────────────────────────────────────────────────────

## build: Build production Docker images
build:
	$(DOCKER_COMPOSE) build

## build-backend: Build production backend release
build-backend:
	cd $(BACKEND_DIR) && MIX_ENV=prod mix do deps.get, assets.deploy, release

## build-frontend: Build production frontend assets
build-frontend:
	cd $(FRONTEND_DIR) && npm run build

# ── Setup ────────────────────────────────────────────────────────────────────

## setup: Install all dependencies (backend + frontend + optimizer)
setup:
	./scripts/setup.sh

## deps-backend: Install Elixir dependencies
deps-backend:
	cd $(BACKEND_DIR) && mix deps.get

## deps-frontend: Install Node.js dependencies
deps-frontend:
	cd $(FRONTEND_DIR) && npm install

## deps-optimizer: Install Python dependencies
deps-optimizer:
	cd $(OPTIMIZER_DIR) && pip install -r requirements.txt

# ── Utilities ────────────────────────────────────────────────────────────────

## logs: Tail logs from all Docker services
logs:
	$(DOCKER_COMPOSE) logs -f

## logs-backend: Tail backend logs only
logs-backend:
	$(DOCKER_COMPOSE) logs -f backend

## shell-backend: Open an IEx shell in the running backend container
shell-backend:
	$(DOCKER_COMPOSE) exec backend iex -S mix

## gen-secret: Generate a new Phoenix secret key
gen-secret:
	cd $(BACKEND_DIR) && mix phx.gen.secret

## help: Show this help message
help:
	@echo "RouteMind — available make targets:"
	@echo ""
	@grep -E '^##' Makefile | sed 's/## /  /' | column -t -s ':'
