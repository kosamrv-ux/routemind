defmodule RoutemindWeb.StopJSON do
  @moduledoc "JSON serialization for Stop resources."

  alias Routemind.Stops.Stop

  def index(%{stops: stops, meta: meta}) do
    %{data: Enum.map(stops, &data/1), meta: meta}
  end

  def show(%{stop: stop}), do: %{data: data(stop)}

  defp data(%Stop{} = s) do
    base = %{
      id: s.id,
      fleet_id: s.fleet_id,
      name: s.name,
      stop_type: s.stop_type,
      address_line1: s.address_line1,
      address_line2: s.address_line2,
      city: s.city,
      state: s.state,
      postal_code: s.postal_code,
      contact_name: s.contact_name,
      contact_phone: s.contact_phone,
      service_time_s: s.service_time_s,
      time_window_open: s.time_window_open,
      time_window_close: s.time_window_close,
      notes: s.notes,
      inserted_at: s.inserted_at,
      updated_at: s.updated_at
    }

    if s.location do
      {lng, lat} = s.location.coordinates
      Map.merge(base, %{lat: lat, lng: lng})
    else
      Map.merge(base, %{lat: nil, lng: nil})
    end
  end
end
