defmodule Routemind.Repo.Migrations.CreateRoutes do
  use Ecto.Migration

  def change do
    create table(:routes, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :fleet_id, references(:fleets, type: :binary_id, on_delete: :restrict), null: false
      add :name, :string, size: 255
      add :status, :string, null: false, default: "draft", size: 30
      add :planned_date, :date, null: false
      add :optimization_job_id, :string, size: 100
      add :solver_status, :string, size: 30
      add :solve_time_ms, :integer
      add :total_stops, :integer, null: false, default: 0
      add :total_distance_m, :bigint
      add :total_duration_s, :integer
      add :total_demand_kg, :decimal, precision: 10, scale: 2
      add :dispatched_at, :utc_datetime_usec
      add :completed_at, :utc_datetime_usec
      add :created_by_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :metadata, :map, null: false, default: %{}

      timestamps(type: :utc_datetime_usec)
    end

    create index(:routes, [:fleet_id])
    create index(:routes, [:fleet_id, :status])
    create index(:routes, [:fleet_id, :planned_date])

    execute(
      "ALTER TABLE routes ADD CONSTRAINT routes_status_check CHECK (status IN ('draft', 'optimizing', 'ready', 'dispatched', 'in_progress', 'completed', 'cancelled'))",
      "ALTER TABLE routes DROP CONSTRAINT routes_status_check"
    )
  end
end
