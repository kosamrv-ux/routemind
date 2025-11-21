#!/usr/bin/env bash
# RouteMind development environment setup script.
# Run once after cloning: ./scripts/setup.sh

set -euo pipefail

YELLOW='\033[1;33m'
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

info()    { echo -e "${GREEN}[setup]${NC} $1"; }
warning() { echo -e "${YELLOW}[warn]${NC} $1"; }
error()   { echo -e "${RED}[error]${NC} $1"; exit 1; }

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

info "RouteMind dev environment setup"
echo "  Working directory: $REPO_ROOT"
echo ""

# ── Check prerequisites ───────────────────────────────────────────────────────

info "Checking prerequisites..."

check_tool() {
  if ! command -v "$1" &>/dev/null; then
    error "$1 is required but not installed. See README.md for install instructions."
  fi
  echo "  ✓ $1 $(eval "$1 --version 2>&1 | head -1")"
}

check_tool docker
check_tool mix
check_tool npm
check_tool python3

# ── Environment file ──────────────────────────────────────────────────────────

info "Setting up environment file..."
if [ ! -f "$REPO_ROOT/.env" ]; then
  cp "$REPO_ROOT/.env.example" "$REPO_ROOT/.env"
  echo "  ✓ Created .env from .env.example"
  echo ""
  warning "IMPORTANT: Edit .env and set SECRET_KEY_BASE, GUARDIAN_SECRET, and MAPBOX_TOKEN"
  echo ""
else
  echo "  ✓ .env already exists — skipping"
fi

# ── Backend dependencies ──────────────────────────────────────────────────────

info "Installing Elixir dependencies..."
cd "$REPO_ROOT/backend"
mix local.hex --force --if-missing
mix local.rebar --force --if-missing
mix deps.get
echo "  ✓ Elixir deps installed"

# ── Frontend dependencies ─────────────────────────────────────────────────────

info "Installing Node.js dependencies..."
cd "$REPO_ROOT/frontend"
npm install
echo "  ✓ Node.js deps installed"

# ── Python optimizer dependencies ─────────────────────────────────────────────

info "Setting up Python optimizer..."
cd "$REPO_ROOT/optimizer"

if [ ! -d ".venv" ]; then
  python3 -m venv .venv
  echo "  ✓ Created Python virtualenv at optimizer/.venv"
fi

# shellcheck disable=SC1091
source .venv/bin/activate
pip install --quiet --upgrade pip
pip install --quiet -r requirements.txt -r requirements-dev.txt
echo "  ✓ Python deps installed"
deactivate

# ── Docker infra ──────────────────────────────────────────────────────────────

info "Starting infrastructure services (PostgreSQL + Redis)..."
cd "$REPO_ROOT"
docker compose up -d db cache

echo "  Waiting for PostgreSQL to be ready..."
until docker compose exec -T db pg_isready -U routemind -d routemind_dev &>/dev/null; do
  sleep 1
done
echo "  ✓ PostgreSQL ready"

# ── Database setup ────────────────────────────────────────────────────────────

info "Running database migrations..."
cd "$REPO_ROOT/backend"
MIX_ENV=dev mix ecto.create --quiet || true
MIX_ENV=dev mix ecto.migrate
echo "  ✓ Migrations applied"

echo ""
info "Setup complete! Run 'make dev' to start the full development stack."
echo ""
echo "  Dashboard:  http://localhost:5173"
echo "  API:        http://localhost:4000/api/v1"
echo "  Optimizer:  http://localhost:8000"
echo ""
