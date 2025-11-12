defmodule Routemind.Repo.Migrations.CreateGpsEvents do
  use Ecto.Migration

  def up do
    # Create the partitioned parent table (no data stored directly here)
    execute("""
    CREATE TABLE gps_events (
      id              BIGSERIAL,
      vehicle_id      UUID NOT NULL,
      fleet_id        UUID NOT NULL,
      position        geometry(Point, 4326) NOT NULL,
      altitude_m      NUMERIC(7,2),
      speed_kmh       NUMERIC(6,2),
      heading_deg     NUMERIC(5,2),
      accuracy_m      NUMERIC(6,2),
      hdop            NUMERIC(4,2),
      satellite_count SMALLINT,
      recorded_at     TIMESTAMPTZ NOT NULL,
      received_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
      raw_payload     JSONB,
      PRIMARY KEY (id, recorded_at)
    ) PARTITION BY RANGE (recorded_at)
    """)

    # Create initial monthly partitions for the development period
    execute("""
    CREATE TABLE gps_events_2025_11 PARTITION OF gps_events
      FOR VALUES FROM ('2025-11-01') TO ('2025-12-01')
    """)

    execute("""
    CREATE TABLE gps_events_2025_12 PARTITION OF gps_events
      FOR VALUES FROM ('2025-12-01') TO ('2026-01-01')
    """)

    execute("""
    CREATE TABLE gps_events_2026_01 PARTITION OF gps_events
      FOR VALUES FROM ('2026-01-01') TO ('2026-02-01')
    """)

    # Indexes on partitioned table (apply to all partitions)
    execute("CREATE INDEX idx_gps_events_vehicle_recorded ON gps_events(vehicle_id, recorded_at DESC)")
    execute("CREATE INDEX idx_gps_events_fleet ON gps_events(fleet_id, recorded_at DESC)")
    execute("CREATE INDEX idx_gps_events_position ON gps_events USING GIST (position)")
  end

  def down do
    execute("DROP TABLE IF EXISTS gps_events CASCADE")
  end
end
