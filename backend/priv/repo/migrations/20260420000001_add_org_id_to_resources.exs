defmodule Routemind.Repo.Migrations.AddOrgIdToResources do
  use Ecto.Migration

  def change do
    # Create organizations table
    create table(:organizations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :slug, :string, null: false
      add :plan, :string, null: false, default: "starter"
      add :settings, :map, default: %{}
      add :sso_enabled, :boolean, default: false
      add :sso_provider, :string
      add :sso_domain, :string
      add :max_vehicles, :integer, default: 50
      add :max_drivers, :integer, default: 100
      add :inserted_at, :utc_datetime_usec, null: false
      add :updated_at, :utc_datetime_usec, null: false
    end

    create unique_index(:organizations, [:slug])

    # Add org_id to all tenant-scoped tables
    alter table(:fleets) do
      add :org_id, references(:organizations, type: :binary_id, on_delete: :delete_all)
    end

    alter table(:vehicles) do
      add :org_id, references(:organizations, type: :binary_id, on_delete: :delete_all)
    end

    alter table(:drivers) do
      add :org_id, references(:organizations, type: :binary_id, on_delete: :delete_all)
    end

    alter table(:routes) do
      add :org_id, references(:organizations, type: :binary_id, on_delete: :delete_all)
    end

    alter table(:stops) do
      add :org_id, references(:organizations, type: :binary_id, on_delete: :delete_all)
    end

    alter table(:users) do
      add :org_id, references(:organizations, type: :binary_id, on_delete: :nilify_all)
      add :role, :string, null: false, default: "member"
    end

    # Index for fast org-scoped queries (most common access pattern)
    create index(:fleets, [:org_id])
    create index(:vehicles, [:org_id])
    create index(:drivers, [:org_id])
    create index(:routes, [:org_id])
    create index(:stops, [:org_id])
    create index(:users, [:org_id])

    # Composite unique: slug is unique within org for fleets
    create unique_index(:fleets, [:org_id, :name])
  end
end
