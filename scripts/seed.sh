#!/usr/bin/env bash
# Run Elixir seed script to load development fixtures.
# Requires the backend to be configured and the database to exist.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "[seed] Loading development seed data..."
cd "$REPO_ROOT/backend"
MIX_ENV=dev mix run priv/repo/seeds.exs
echo "[seed] Done."
