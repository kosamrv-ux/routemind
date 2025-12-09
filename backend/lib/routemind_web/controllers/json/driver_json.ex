defmodule RoutemindWeb.DriverJSON do
  @moduledoc "JSON serialization for Driver resources."

  alias Routemind.Drivers.Driver

  def index(%{drivers: drivers, meta: meta}) do
    %{data: Enum.map(drivers, &data/1), meta: meta}
  end

  def show(%{driver: driver}), do: %{data: data(driver)}

  def performance(%{driver: driver, metrics: metrics}) do
    %{
      data: %{
        driver_id: driver.id,
        name: "#{driver.first_name} #{driver.last_name}",
        metrics: metrics
      }
    }
  end

  defp data(%Driver{} = d) do
    %{
      id: d.id,
      fleet_id: d.fleet_id,
      first_name: d.first_name,
      last_name: d.last_name,
      email: d.email,
      phone: d.phone,
      license_number: d.license_number,
      license_class: d.license_class,
      license_expiry: d.license_expiry,
      status: d.status,
      on_shift: d.on_shift,
      shift_started_at: d.shift_started_at,
      performance_score: d.performance_score,
      total_deliveries: d.total_deliveries,
      inserted_at: d.inserted_at,
      updated_at: d.updated_at
    }
  end
end
