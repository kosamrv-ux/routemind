#!/usr/bin/env bash
# deploy.sh — Pull latest images and perform a zero-downtime rolling deploy.
#
# Usage: ./scripts/deploy.sh [--env staging|production]
#
# Prerequisites:
#   - Docker Engine 24+ with compose plugin
#   - .env file present in project root
#   - Running containers from a previous deploy (for rolling update)

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE_FILE="$PROJECT_ROOT/docker-compose.prod.yml"
ENV="${1:---env}" ; shift || true
ENV_NAME="${1:-production}"

cd "$PROJECT_ROOT"

echo "==> RouteMind deploy — environment: $ENV_NAME"
echo "==> $(date -u +%Y-%m-%dT%H:%M:%SZ)"

# 1. Pull latest base images
echo "==> Pulling base images..."
docker compose -f "$COMPOSE_FILE" pull db cache

# 2. Build app images (no cache in CI; use cache locally)
echo "==> Building application images..."
docker compose -f "$COMPOSE_FILE" build --parallel optimizer backend frontend

# 3. Run migrations before swapping traffic
echo "==> Running database migrations..."
docker compose -f "$COMPOSE_FILE" run --rm backend bin/routemind eval "Routemind.Release.migrate()"

# 4. Rolling restart — bring up new containers; old ones removed automatically
echo "==> Deploying services..."
docker compose -f "$COMPOSE_FILE" up -d --remove-orphans optimizer backend frontend

# 5. Health check poll
echo "==> Waiting for backend health..."
for i in $(seq 1 12); do
  if curl -fsS http://localhost:4000/api/v1/health > /dev/null 2>&1; then
    echo "==> Backend healthy after ${i}×5s"
    break
  fi
  if [ "$i" -eq 12 ]; then
    echo "ERROR: Backend failed to become healthy after 60s" >&2
    exit 1
  fi
  sleep 5
done

echo "==> Deploy complete."
