defmodule Routemind.Repo.Migrations.CreateShiftLogs do
  use Ecto.Migration

  def change do
    create table(:shift_logs, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :driver_id, references(:drivers, type: :binary_id, on_delete: :delete_all), null: false
      add :vehicle_id, references(:vehicles, type: :binary_id, on_delete: :nilify_all)
      add :route_id, references(:routes, type: :binary_id, on_delete: :nilify_all)
      add :shift_start, :utc_datetime_usec, null: false
      add :shift_end, :utc_datetime_usec
      add :break_minutes, :integer, null: false, default: 0
      add :drive_minutes, :integer
      add :distance_km, :decimal, precision: 8, scale: 2
      add :stops_completed, :integer, null: false, default: 0
      add :on_time_rate, :decimal, precision: 5, scale: 2
      add :notes, :text

      add :inserted_at, :utc_datetime_usec, null: false, default: fragment("now()")
    end

    create index(:shift_logs, [:driver_id, :shift_start])
    create index(:shift_logs, [:route_id])
    create index(:shift_logs, [:vehicle_id])
  end
end
