defmodule Routemind.Repo.Migrations.CreateProofOfDeliveries do
  use Ecto.Migration

  def change do
    create table(:proof_of_deliveries, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :stop_id, references(:stops, type: :binary_id, on_delete: :delete_all), null: false
      add :driver_id, references(:drivers, type: :binary_id, on_delete: :nilify_all)
      add :photo_url, :string
      add :signature, :text
      add :notes, :string
      add :recipient, :string
      add :geo_location, :geometry

      timestamps(updated_at: false)
    end

    create unique_index(:proof_of_deliveries, [:stop_id])
    create index(:proof_of_deliveries, [:driver_id])
  end
end
