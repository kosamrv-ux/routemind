defmodule Routemind.Repo.Migrations.CreateAuditLogs do
  use Ecto.Migration

  def change do
    create table(:audit_logs, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :event, :string, null: false
      add :actor_id, :binary_id
      add :actor_email, :string
      add :target_id, :binary_id
      add :fleet_id, :binary_id
      add :ip_address, :string
      add :user_agent, :string
      add :metadata, :map, default: "{}"
      add :inserted_at, :utc_datetime, null: false
    end

    create index(:audit_logs, [:actor_id])
    create index(:audit_logs, [:fleet_id])
    create index(:audit_logs, [:event])
    create index(:audit_logs, [:inserted_at])
  end
end
