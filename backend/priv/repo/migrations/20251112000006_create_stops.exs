defmodule Routemind.Repo.Migrations.CreateStops do
  use Ecto.Migration

  def change do
    create table(:stops, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :fleet_id, references(:fleets, type: :binary_id, on_delete: :restrict), null: false
      add :name, :string, null: false, size: 255
      add :stop_type, :string, null: false, size: 20
      add :location, :geometry, null: false
      add :address_line1, :string, size: 255
      add :address_line2, :string, size: 100
      add :city, :string, size: 100
      add :state_province, :string, size: 100
      add :postal_code, :string, size: 20
      add :country_code, :string, size: 2
      add :contact_name, :string, size: 200
      add :contact_phone, :string, size: 30
      add :contact_notes, :text
      add :demand_kg, :decimal, null: false, precision: 8, scale: 2, default: 0
      add :demand_volume_m3, :decimal, precision: 6, scale: 2
      add :time_window_open, :utc_datetime_usec
      add :time_window_close, :utc_datetime_usec
      add :service_time_s, :integer, null: false, default: 300
      add :priority, :smallint, null: false, default: 5

      timestamps(type: :utc_datetime_usec)
    end

    create index(:stops, [:fleet_id])
    create index(:stops, [:fleet_id, :stop_type])
    execute("CREATE INDEX idx_stops_location ON stops USING GIST (location)",
            "DROP INDEX IF EXISTS idx_stops_location")
    execute("CREATE INDEX idx_stops_name_trgm ON stops USING GIN (name gin_trgm_ops)",
            "DROP INDEX IF EXISTS idx_stops_name_trgm")

    execute(
      "ALTER TABLE stops ADD CONSTRAINT stops_stop_type_check CHECK (stop_type IN ('depot', 'pickup', 'delivery', 'waypoint'))",
      "ALTER TABLE stops DROP CONSTRAINT stops_stop_type_check"
    )

    execute(
      "ALTER TABLE stops ADD CONSTRAINT stops_priority_check CHECK (priority BETWEEN 1 AND 10)",
      "ALTER TABLE stops DROP CONSTRAINT stops_priority_check"
    )
  end
end
