defmodule Routemind.Repo.Migrations.CreateVehicles do
  use Ecto.Migration

  def change do
    create table(:vehicles, primary_key: false) do
      add :id, :binary_id, primary_key: true, null: false
      add :fleet_id, references(:fleets, type: :binary_id, on_delete: :restrict), null: false
      add :vin, :string, size: 17
      add :plate_number, :string, size: 20
      add :make, :string, size: 50
      add :model, :string, size: 50
      add :year, :smallint
      add :vehicle_type, :string, null: false, size: 30
      add :capacity_kg, :decimal, null: false, precision: 8, scale: 2
      add :capacity_volume_m3, :decimal, precision: 6, scale: 2
      add :fuel_type, :string, default: "diesel", size: 20
      add :fuel_efficiency_l100km, :decimal, precision: 5, scale: 2
      add :last_position, :geometry
      add :last_gps_at, :utc_datetime_usec
      add :current_driver_id, references(:drivers, type: :binary_id, on_delete: :nilify_all)
      add :current_route_id, :binary_id
      add :odometer_km, :decimal, precision: 10, scale: 2
      add :status, :string, null: false, default: "available", size: 20
      add :telematics_device_id, :string, size: 100

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:vehicles, [:vin], where: "vin IS NOT NULL")
    create index(:vehicles, [:fleet_id])
    create index(:vehicles, [:fleet_id, :status])
    execute("CREATE INDEX idx_vehicles_last_position ON vehicles USING GIST (last_position) WHERE last_position IS NOT NULL",
            "DROP INDEX IF EXISTS idx_vehicles_last_position")

    execute(
      "ALTER TABLE vehicles ADD CONSTRAINT vehicles_vehicle_type_check CHECK (vehicle_type IN ('van', 'box_truck', 'semi', 'flatbed', 'refrigerated', 'motorcycle'))",
      "ALTER TABLE vehicles DROP CONSTRAINT vehicles_vehicle_type_check"
    )

    execute(
      "ALTER TABLE vehicles ADD CONSTRAINT vehicles_status_check CHECK (status IN ('available', 'dispatched', 'in_transit', 'maintenance', 'retired'))",
      "ALTER TABLE vehicles DROP CONSTRAINT vehicles_status_check"
    )

    execute(
      "ALTER TABLE vehicles ADD CONSTRAINT vehicles_fuel_type_check CHECK (fuel_type IN ('diesel', 'petrol', 'electric', 'hybrid', 'cng'))",
      "ALTER TABLE vehicles DROP CONSTRAINT vehicles_fuel_type_check"
    )
  end
end
