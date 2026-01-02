defmodule Routemind.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :fleet_id, references(:fleets, type: :binary_id, on_delete: :restrict)
      add :driver_id, references(:drivers, type: :binary_id, on_delete: :nilify_all)
      add :email, :citext, null: false
      add :password_hash, :string, null: false
      add :first_name, :string, null: false
      add :last_name, :string, null: false
      add :role, :string, null: false, default: "dispatcher"
      add :active, :boolean, null: false, default: true
      add :last_sign_in_at, :utc_datetime

      timestamps()
    end

    create unique_index(:users, [:email])
    create index(:users, [:fleet_id])
    create index(:users, [:role])
  end
end
