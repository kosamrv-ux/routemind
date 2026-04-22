defmodule Routemind.Repo.Migrations.CreateWebhookTables do
  use Ecto.Migration

  def change do
    create table(:webhook_subscriptions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :org_id, references(:organizations, type: :binary_id, on_delete: :delete_all), null: false
      add :url, :string, null: false, size: 2048
      add :secret, :string, null: false
      add :events, {:array, :string}, null: false, default: []
      add :active, :boolean, null: false, default: true
      add :description, :string
      add :failure_count, :integer, null: false, default: 0
      add :last_triggered_at, :utc_datetime_usec
      add :last_error, :text
      timestamps(type: :utc_datetime_usec)
    end

    create index(:webhook_subscriptions, [:org_id])
    create unique_index(:webhook_subscriptions, [:org_id, :url])

    create table(:webhook_deliveries, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :subscription_id, references(:webhook_subscriptions, type: :binary_id, on_delete: :delete_all), null: false
      add :org_id, references(:organizations, type: :binary_id, on_delete: :delete_all), null: false
      add :event_type, :string, null: false
      add :request_body, :text
      add :response_status, :integer
      add :error, :text
      add :delivered_at, :utc_datetime_usec
      timestamps(type: :utc_datetime_usec)
    end

    create index(:webhook_deliveries, [:subscription_id])
    create index(:webhook_deliveries, [:org_id, :inserted_at])
  end
end
