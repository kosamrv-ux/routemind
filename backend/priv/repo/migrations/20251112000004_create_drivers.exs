defmodule Routemind.Repo.Migrations.CreateDrivers do
  use Ecto.Migration

  def change do
    create table(:drivers, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :fleet_id, references(:fleets, type: :binary_id, on_delete: :restrict), null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :employee_id, :string, size: 50
      add :first_name, :string, null: false, size: 100
      add :last_name, :string, null: false, size: 100
      add :phone, :string, null: false, size: 30
      add :license_number, :string, size: 50
      add :license_class, :string, size: 10
      add :license_expiry, :date
      add :max_shift_hours, :decimal, null: false, precision: 4, scale: 2, default: 10.0
      add :status, :string, null: false, default: "available", size: 20
      add :performance_score, :decimal, precision: 5, scale: 2
      add :total_routes_completed, :integer, null: false, default: 0

      timestamps(type: :utc_datetime_usec)
    end

    create index(:drivers, [:fleet_id])
    create index(:drivers, [:fleet_id, :status])
    create index(:drivers, [:user_id])

    execute(
      "ALTER TABLE drivers ADD CONSTRAINT drivers_status_check CHECK (status IN ('available', 'on_shift', 'off_shift', 'suspended'))",
      "ALTER TABLE drivers DROP CONSTRAINT drivers_status_check"
    )
  end
end
