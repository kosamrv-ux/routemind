defmodule Routemind.Repo.Migrations.CreateGeofences do
  use Ecto.Migration

  def change do
    create table(:geofences, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :fleet_id, references(:fleets, type: :binary_id, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :description, :string
      add :boundary, :geometry, null: false
      add :trigger_mode, :string, null: false, default: "both"
      add :active, :boolean, null: false, default: true
      add :metadata, :map, default: "{}"

      timestamps()
    end

    create index(:geofences, [:fleet_id])
    create index(:geofences, [:active])
    create unique_index(:geofences, [:fleet_id, :name])
    execute "CREATE INDEX geofences_boundary_idx ON geofences USING GIST (boundary)"
  end
end
