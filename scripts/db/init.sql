-- Initialization script run once when the PostgreSQL container is first created.
-- Enables required extensions on the development database.

-- PostGIS for geospatial column types and functions
CREATE EXTENSION IF NOT EXISTS postgis;

-- PostGIS topology (needed for some advanced geometry operations)
CREATE EXTENSION IF NOT EXISTS postgis_topology;

-- pg_trgm for fuzzy text search on stop addresses and driver names
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- pgcrypto for gen_random_uuid() (available in PG15+ natively but kept for clarity)
CREATE EXTENSION IF NOT EXISTS pgcrypto;
