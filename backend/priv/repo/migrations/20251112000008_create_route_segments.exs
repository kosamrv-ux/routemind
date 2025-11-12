defmodule Routemind.Repo.Migrations.CreateRouteSegments do
  use Ecto.Migration

  def change do
    create table(:route_segments, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :route_id, references(:routes, type: :binary_id, on_delete: :delete_all), null: false
      add :vehicle_id, references(:vehicles, type: :binary_id, on_delete: :restrict), null: false
      add :driver_id, references(:drivers, type: :binary_id, on_delete: :nilify_all)
      add :sequence_number, :smallint, null: false
      add :from_stop_id, references(:stops, type: :binary_id, on_delete: :restrict), null: false
      add :to_stop_id, references(:stops, type: :binary_id, on_delete: :restrict), null: false
      add :distance_m, :integer, null: false
      add :duration_s, :integer, null: false
      add :geometry, :geometry
      add :planned_arrival, :utc_datetime_usec, null: false
      add :planned_departure, :utc_datetime_usec, null: false
      add :actual_arrival, :utc_datetime_usec
      add :actual_departure, :utc_datetime_usec
      add :status, :string, null: false, default: "pending", size: 20

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:route_segments, [:route_id, :vehicle_id, :sequence_number])
    create index(:route_segments, [:route_id])
    create index(:route_segments, [:vehicle_id])
    execute("CREATE INDEX idx_route_segments_geometry ON route_segments USING GIST (geometry) WHERE geometry IS NOT NULL",
            "DROP INDEX IF EXISTS idx_route_segments_geometry")

    execute(
      "ALTER TABLE route_segments ADD CONSTRAINT route_segments_status_check CHECK (status IN ('pending', 'in_transit', 'arrived', 'departed', 'skipped'))",
      "ALTER TABLE route_segments DROP CONSTRAINT route_segments_status_check"
    )
  end
end
