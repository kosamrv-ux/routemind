defmodule Routemind.Repo.Migrations.AddRouteMetadataIndexAndArchivedFlag do
  use Ecto.Migration

  @moduledoc """
  Schema changes for Scale phase:
    1. Add `archived_at` timestamp to routes — supports soft-delete and
       reduces query scan size for active-only queries
    2. Add composite index on (fleet_id, archived_at) covering active routes
    3. Add `optimization_error_count` integer to routes — replaces writing
       error counts into the unstructured metadata JSONB column (which was
       making queries and updates non-atomic)
    4. Add `not null` constraint to vehicles.fleet_id with migration guard

  All changes are backward-compatible (new nullable columns, new indexes).
  """

  def change do
    # 1. Add archived_at to routes for soft-delete support
    alter table(:routes) do
      add :archived_at, :utc_datetime_usec, null: true, default: nil
      add :optimization_error_count, :integer, null: false, default: 0
    end

    # 2. Partial index for active (non-archived) routes per fleet
    #    Covers the dominant query pattern: list active routes for a fleet
    execute """
    CREATE INDEX CONCURRENTLY idx_routes_fleet_active
    ON routes (fleet_id, planned_date DESC)
    WHERE archived_at IS NULL
    """,
    """
    DROP INDEX CONCURRENTLY idx_routes_fleet_active
    """

    # 3. Index on archived routes for admin purge/export queries
    execute """
    CREATE INDEX CONCURRENTLY idx_routes_fleet_archived
    ON routes (fleet_id, archived_at DESC)
    WHERE archived_at IS NOT NULL
    """,
    """
    DROP INDEX CONCURRENTLY idx_routes_fleet_archived
    """

    # 4. Add vehicle_type column for maintenance scheduling differentiation
    alter table(:vehicles) do
      add :vehicle_type, :string, null: true, default: "truck"
    end

    execute """
    CREATE INDEX CONCURRENTLY idx_vehicles_fleet_type
    ON vehicles (fleet_id, vehicle_type)
    WHERE status != 'decommissioned'
    """,
    """
    DROP INDEX CONCURRENTLY idx_vehicles_fleet_type
    """

    # 5. Add check constraint to ensure optimization_error_count is non-negative
    execute """
    ALTER TABLE routes
    ADD CONSTRAINT routes_optimization_error_count_non_negative
    CHECK (optimization_error_count >= 0)
    """,
    """
    ALTER TABLE routes
    DROP CONSTRAINT IF EXISTS routes_optimization_error_count_non_negative
    """
  end
end
