defmodule Routemind.Repo.Migrations.CreateEtaPredictions do
  use Ecto.Migration

  def change do
    create table(:eta_predictions, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :route_segment_id, references(:route_segments, type: :binary_id, on_delete: :delete_all), null: false
      add :vehicle_id, references(:vehicles, type: :binary_id, on_delete: :delete_all), null: false
      add :stop_id, references(:stops, type: :binary_id, on_delete: :delete_all), null: false
      add :predicted_arrival, :utc_datetime_usec, null: false
      add :confidence_low, :utc_datetime_usec, null: false
      add :confidence_high, :utc_datetime_usec, null: false
      add :delay_minutes, :integer, null: false, default: 0
      add :model_version, :string, null: false, default: "v1", size: 20
      add :trigger, :string, null: false, size: 30
      add :predicted_at, :utc_datetime_usec, null: false

      # No updated_at — predictions are immutable; new prediction = new row
    end

    create index(:eta_predictions, [:route_segment_id, :predicted_at])
    create index(:eta_predictions, [:vehicle_id, :predicted_at])
    create index(:eta_predictions, [:stop_id])

    execute(
      "ALTER TABLE eta_predictions ADD CONSTRAINT eta_predictions_trigger_check CHECK (trigger IN ('initial', 'gps_update', 'manual', 'traffic'))",
      "ALTER TABLE eta_predictions DROP CONSTRAINT eta_predictions_trigger_check"
    )
  end
end
