defmodule Routemind.Repo.Migrations.AddWebhookDeliveriesTable do
  use Ecto.Migration

  def change do
    create table(:webhook_deliveries, primary_key: false) do
      add :id, :uuid, primary_key: true, default: fragment("gen_random_uuid()")
      add :fleet_id, references(:fleets, type: :uuid, on_delete: :delete_all), null: false
      add :event, :string, null: false
      add :webhook_url, :string, null: false
      add :status, :string, null: false, default: "pending"
      # "pending" | "delivered" | "failed" | "cancelled"

      add :attempt_count, :integer, null: false, default: 0
      add :last_attempted_at, :utc_datetime_usec
      add :delivered_at, :utc_datetime_usec
      add :http_status, :integer
      add :error_message, :text

      add :payload, :map, null: false
      add :oban_job_id, :bigint

      timestamps(type: :utc_datetime_usec)
    end

    create index(:webhook_deliveries, [:fleet_id])
    create index(:webhook_deliveries, [:status, :last_attempted_at])
    create index(:webhook_deliveries, [:event])
  end
end
