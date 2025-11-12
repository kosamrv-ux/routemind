defmodule Routemind.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :fleet_id, references(:fleets, type: :binary_id, on_delete: :restrict), null: false
      add :email, :string, null: false, size: 255
      add :hashed_password, :string, null: false, size: 255
      add :first_name, :string, null: false, size: 100
      add :last_name, :string, null: false, size: 100
      add :role, :string, null: false, size: 30
      add :phone, :string, size: 30
      add :last_sign_in_at, :utc_datetime_usec
      add :status, :string, null: false, default: "active", size: 20

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:users, [:email])
    create index(:users, [:fleet_id])
    create index(:users, [:fleet_id, :role])

    execute(
      "ALTER TABLE users ADD CONSTRAINT users_role_check CHECK (role IN ('fleet_admin', 'dispatcher', 'analyst', 'driver'))",
      "ALTER TABLE users DROP CONSTRAINT users_role_check"
    )

    execute(
      "ALTER TABLE users ADD CONSTRAINT users_status_check CHECK (status IN ('active', 'invited', 'suspended'))",
      "ALTER TABLE users DROP CONSTRAINT users_status_check"
    )
  end
end
