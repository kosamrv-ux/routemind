defmodule Routemind.Repo.Migrations.CreateFleets do
  use Ecto.Migration

  def change do
    create table(:fleets, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :name, :string, null: false, size: 255
      add :slug, :string, null: false, size: 100
      add :timezone, :string, null: false, default: "UTC", size: 50
      add :country_code, :string, null: false, size: 2
      add :depot_location, :geometry
      add :depot_address, :text
      add :settings, :map, null: false, default: %{}
      add :status, :string, null: false, default: "active", size: 20

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:fleets, [:slug])

    execute(
      "ALTER TABLE fleets ADD CONSTRAINT fleets_status_check CHECK (status IN ('active', 'suspended', 'cancelled'))",
      "ALTER TABLE fleets DROP CONSTRAINT fleets_status_check"
    )
  end
end
