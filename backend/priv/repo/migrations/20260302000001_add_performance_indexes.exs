defmodule Routemind.Repo.Migrations.AddPerformanceIndexes do
  use Ecto.Migration

  @moduledoc """
  Adds missing indexes identified during Q1 2026 profiling session.

  Problem queries (from pg_stat_statements, 2026-03-01):
    1. routes: fleet_id + status filter with planned_date sort — full seq scan
       on table with 180k rows, avg 340 ms
    2. gps_events: vehicle_id + occurred_at range — missing composite index,
       avg 820 ms for 24-hour window queries
    3. route_segments: route_id + status — used by EtaBatchWorker on every
       cron tick, seq scan on 1.4M rows
    4. drivers: fleet_id partial index on active drivers — high-frequency
       list endpoint, seq scan returning ~5% of table rows
    5. stops: partial index on undelivered stops — batch update endpoint

  All indexes created CONCURRENTLY to avoid locking the table during deploy.
  """

  def up do
    # 1. Routes: composite index for list endpoint filters
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_routes_fleet_status_date
    ON routes (fleet_id, status, planned_date DESC)
    INCLUDE (id, name, total_stops, total_distance_m, inserted_at)
    """

    # 2. GPS events: composite for time-range vehicle queries
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_gps_events_vehicle_occurred
    ON gps_events (vehicle_id, occurred_at DESC)
    INCLUDE (lat, lon, speed_kmh, heading_deg)
    """

    # 3. GPS events: partial index for recent events (last 7 days) — covers
    #    the 90th-percentile query pattern without indexing archived partitions
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_gps_events_recent
    ON gps_events (vehicle_id, occurred_at DESC)
    WHERE occurred_at >= NOW() - INTERVAL '7 days'
    """

    # 4. Route segments: composite for ETA worker queries
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_route_segments_route_status
    ON route_segments (route_id, status, sequence_number ASC)
    WHERE status IN ('pending', 'in_transit')
    """

    # 5. Drivers: partial index for active drivers per fleet
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_drivers_fleet_active
    ON drivers (fleet_id, inserted_at DESC)
    WHERE status = 'active'
    """

    # 6. Stops: partial index for pending stops (batch update endpoint)
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_stops_route_pending
    ON stops (route_id, sequence ASC)
    WHERE status IN ('pending', 'attempted')
    """

    # 7. Geofences: GIST spatial index (was missing on polygon column)
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_geofences_boundary_gist
    ON geofences USING GIST (boundary)
    WHERE active = true
    """

    # 8. Audit logs: composite for user audit trail queries
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_audit_logs_actor_inserted
    ON audit_logs (actor_id, inserted_at DESC, action)
    """
  end

  def down do
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_routes_fleet_status_date"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_gps_events_vehicle_occurred"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_gps_events_recent"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_route_segments_route_status"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_drivers_fleet_active"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_stops_route_pending"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_geofences_boundary_gist"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_audit_logs_actor_inserted"
  end
end
