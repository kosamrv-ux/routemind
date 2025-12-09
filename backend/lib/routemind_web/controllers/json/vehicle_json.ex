defmodule RoutemindWeb.VehicleJSON do
  @moduledoc "JSON serialization for Vehicle resources."

  alias Routemind.Vehicles.Vehicle

  def index(%{vehicles: vehicles, meta: meta}) do
    %{data: Enum.map(vehicles, &data/1), meta: meta}
  end

  def show(%{vehicle: vehicle}), do: %{data: data(vehicle)}

  def show(%{vehicle: vehicle, live_state: live_state}) do
    %{data: Map.merge(data(vehicle), live_state)}
  end

  defp data(%Vehicle{} = v) do
    base = %{
      id: v.id,
      fleet_id: v.fleet_id,
      registration: v.registration,
      vin: v.vin,
      make: v.make,
      model: v.model,
      year: v.year,
      capacity_kg: v.capacity_kg,
      capacity_volume_m3: v.capacity_volume_m3,
      status: v.status,
      fuel_type: v.fuel_type,
      assigned_driver_id: v.assigned_driver_id,
      inserted_at: v.inserted_at,
      updated_at: v.updated_at
    }

    if v.last_position do
      {lng, lat} = v.last_position.coordinates
      Map.merge(base, %{last_lat: lat, last_lng: lng, last_seen_at: v.last_seen_at})
    else
      Map.merge(base, %{last_lat: nil, last_lng: nil, last_seen_at: nil})
    end
  end
end
