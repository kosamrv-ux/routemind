defmodule RoutemindWeb.FleetJSON do
  @moduledoc "JSON serialization for Fleet resources."

  alias Routemind.Fleets.Fleet

  def show(%{fleet: fleet}), do: %{data: data(fleet)}

  defp data(%Fleet{} = f) do
    base = %{
      id: f.id,
      name: f.name,
      slug: f.slug,
      timezone: f.timezone,
      settings: f.settings,
      inserted_at: f.inserted_at,
      updated_at: f.updated_at
    }

    if f.depot_location do
      {lng, lat} = f.depot_location.coordinates
      Map.merge(base, %{depot_lat: lat, depot_lng: lng})
    else
      Map.merge(base, %{depot_lat: nil, depot_lng: nil})
    end
  end
end
