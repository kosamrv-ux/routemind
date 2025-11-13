defmodule Routemind.Fleet.Registry do
  @moduledoc "Named Registry for VehicleProcess instances (vehicle_id → pid)."

  def child_spec(_opts) do
    Registry.child_spec(keys: :unique, name: __MODULE__)
  end
end

defmodule Routemind.Fleet.VehicleSupervisor do
  @moduledoc "DynamicSupervisor that owns VehicleProcess children."

  use DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end
end
