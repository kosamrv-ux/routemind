defmodule Routemind.Repo.Migrations.AddCoveringIndexesFromProfiling do
  @moduledoc """
  Adds covering indexes identified from pg_stat_statements analysis on the
  staging environment under a simulated load of 50 concurrent enterprise orgs.

  Top slow queries identified (p99 > 200ms):

  1. Routes list filtered by org_id + status, ordered by inserted_at DESC
     → partial index on status + covering org_id, inserted_at, id

  2. GPS events queried by vehicle_id + time range for the ETA predictor
     → composite index on (vehicle_id, recorded_at DESC)

  3. Stop bulk-lookup by route_id for the dispatch confirmation response
     → covering index on (route_id, sequence) INCLUDE (lat, lng, eta, status)

  4. Audit log viewer filtered by org_id + action + inserted_at range
     → composite index on (org_id, action, inserted_at DESC)

  All indexes created CONCURRENTLY to avoid table locks in production.
  Estimated creation time on staging (2M routes): ~90s each.
  """

  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    # 1. Routes: org + status filter + time-sort (most common API query pattern)
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS
      idx_routes_org_status_time
    ON routes (org_id, status, inserted_at DESC)
    WHERE archived_at IS NULL
    """

    # 2. GPS events: vehicle time-series for ETA predictor
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS
      idx_gps_events_vehicle_time
    ON gps_events (vehicle_id, recorded_at DESC)
    INCLUDE (lat, lng, speed_kph, heading)
    """

    # 3. Stops: route dispatch response (avoid SELECT * on wide table)
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS
      idx_stops_route_sequence_covering
    ON stops (route_id, sequence ASC)
    INCLUDE (lat, lng, eta, status, label, address)
    """

    # 4. Audit log: enterprise org viewer
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS
      idx_audit_logs_org_action_time
    ON audit_logs (org_id, action, inserted_at DESC)
    """

    # 5. Webhook deliveries: subscription delivery history (admin UI)
    execute """
    CREATE INDEX CONCURRENTLY IF NOT EXISTS
      idx_webhook_deliveries_sub_time
    ON webhook_deliveries (subscription_id, inserted_at DESC)
    INCLUDE (event_type, response_status, delivered_at)
    """
  end

  def down do
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_routes_org_status_time"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_gps_events_vehicle_time"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_stops_route_sequence_covering"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_audit_logs_org_action_time"
    execute "DROP INDEX CONCURRENTLY IF EXISTS idx_webhook_deliveries_sub_time"
  end
end
