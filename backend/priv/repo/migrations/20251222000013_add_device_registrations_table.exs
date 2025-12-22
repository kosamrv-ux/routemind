defmodule Routemind.Repo.Migrations.AddDeviceRegistrationsTable do
  use Ecto.Migration

  def change do
    create table(:device_registrations, primary_key: false) do
      add :id, :uuid, primary_key: true, default: fragment("gen_random_uuid()")
      add :fleet_id, references(:fleets, type: :uuid, on_delete: :delete_all), null: false
      add :vehicle_id, references(:vehicles, type: :uuid, on_delete: :delete_all), null: false

      # Token stored as hash — never store plaintext tokens in SQL
      add :token_hash, :string, null: false
      add :token_prefix, :string, null: false  # e.g. "rtmd_a1b2c3" — for UI display
      add :label, :string  # human-readable name for the device
      add :revoked_at, :utc_datetime_usec
      add :last_seen_at, :utc_datetime_usec
      add :expires_at, :utc_datetime_usec, null: false
      add :registered_by_user_id, references(:users, type: :uuid, on_delete: :nilify_all)

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:device_registrations, [:token_hash])
    create index(:device_registrations, [:fleet_id, :vehicle_id])
    create index(:device_registrations, [:vehicle_id])
    create index(:device_registrations, [:expires_at])
  end
end
