defmodule Routemind.Repo.Migrations.AddGpsEventsPartitioningConfig do
  use Ecto.Migration

  @moduledoc """
  Adds configuration for GPS events table management:
    1. pg_partman extension enablement note (applied manually in ops runbook)
    2. gps_event_partitions tracking table for PartitionMaintenanceWorker
    3. Composite unique constraint on (vehicle_id, occurred_at) for deduplication
       — enables the `on_conflict: :nothing` in IngestBatcher to work correctly
    4. pg_stat_statements reset (via extension) for clean perf baseline post-indexing

  Note: The gps_events table itself was converted to a LIST/RANGE partition table
  in a manual migration applied on 2026-02-15 (before this repository). This
  migration adds the management infrastructure for the Elixir-side maintenance worker.
  """

  def up do
    # Tracking table for partition maintenance worker
    create_if_not_exists table(:gps_event_partitions, primary_key: false) do
      add :partition_name, :string, null: false, primary_key: true
      add :month_start, :date, null: false
      add :month_end, :date, null: false
      add :row_count, :bigint, default: 0
      add :size_bytes, :bigint, default: 0
      add :archived_at, :utc_datetime_usec, null: true
      add :created_at, :utc_datetime_usec, null: false, default: fragment("now()")
    end

    create_if_not_exists index(:gps_event_partitions, [:month_start])
    create_if_not_exists index(:gps_event_partitions, [:archived_at],
      where: "archived_at IS NOT NULL",
      name: :idx_gps_event_partitions_archived
    )

    # Unique constraint for IngestBatcher deduplication
    # (vehicle_id, occurred_at) must be unique — GPS devices can retry
    execute """
    DO $$
    BEGIN
      IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'gps_events_vehicle_id_occurred_at_key'
      ) THEN
        ALTER TABLE gps_events
        ADD CONSTRAINT gps_events_vehicle_id_occurred_at_key
        UNIQUE (vehicle_id, occurred_at);
      END IF;
    END
    $$
    """

    # Record existing partitions in tracking table (backfill)
    execute """
    INSERT INTO gps_event_partitions (partition_name, month_start, month_end)
    SELECT
      child.relname AS partition_name,
      (regexp_match(child.relname, '_(\\d{4})(\\d{2})$'))[1]::integer ||
        '-' || (regexp_match(child.relname, '_(\\d{4})(\\d{2})$'))[2] ||
        '-01' AS month_start,
      (date_trunc('month',
        ((regexp_match(child.relname, '_(\\d{4})(\\d{2})$'))[1]::integer ||
         '-' || (regexp_match(child.relname, '_(\\d{4})(\\d{2})$'))[2] ||
         '-01')::date
      ) + interval '1 month')::date AS month_end
    FROM pg_inherits
    JOIN pg_class parent ON pg_inherits.inhparent = parent.oid
    JOIN pg_class child ON pg_inherits.inhrelid = child.oid
    WHERE parent.relname = 'gps_events'
    ON CONFLICT (partition_name) DO NOTHING
    """
  end

  def down do
    execute "ALTER TABLE gps_events DROP CONSTRAINT IF EXISTS gps_events_vehicle_id_occurred_at_key"
    drop_if_exists table(:gps_event_partitions)
  end
end
