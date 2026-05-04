defmodule RoutemindWeb.V2.VehicleController do
  @moduledoc """
  API v2 Vehicle controller.

  v2 changes:
  - Cursor-based pagination
  - Location embedded in list response (avoids separate /location call)
  - `telematics` field with current speed, heading, fuel level
  - `utilization_pct` derived from active route coverage
  """

  use RoutemindWeb, :controller

  import Routemind.Organizations.TenantQuery
  alias Routemind.{Vehicles}
  alias Routemind.Vehicles.Vehicle

  action_fallback RoutemindWeb.FallbackController

  def index(conn, params) do
    org_id = conn.assigns.current_org.id
    cursor = params["cursor"]
    limit = min(parse_int(params["limit"], 25), 100)
    status_filter = params["status"]

    {vehicles, next_cursor} =
      Vehicles.list_v2(org_id, cursor: cursor, limit: limit, status: status_filter)

    json(conn, %{
      data: Enum.map(vehicles, &format_vehicle/1),
      meta: %{limit: limit, next_cursor: next_cursor, has_more: not is_nil(next_cursor)}
    })
  end

  def show(conn, %{"id" => id}) do
    org_id = conn.assigns.current_org.id

    with {:ok, vehicle} <- get_for_org(Vehicle, id, org_id) do
      json(conn, %{data: format_vehicle_detail(vehicle)})
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp format_vehicle(v) do
    %{
      id: v.id,
      name: v.name,
      license_plate: v.license_plate,
      vehicle_type: v.vehicle_type,
      status: v.status,
      org_id: v.org_id,
      fleet_id: v.fleet_id,
      current_location: format_location(v),
      inserted_at: dt(v.inserted_at)
    }
  end

  defp format_vehicle_detail(v) do
    v
    |> format_vehicle()
    |> Map.merge(%{
      telematics: %{
        speed_kph: Map.get(v, :last_speed_kph),
        heading_deg: Map.get(v, :last_heading),
        fuel_pct: Map.get(v, :fuel_level_pct)
      },
      active_route_id: Map.get(v, :active_route_id),
      utilization_pct: Map.get(v, :utilization_pct)
    })
  end

  defp format_location(v) do
    if not is_nil(v.last_lat) and not is_nil(v.last_lng) do
      %{lat: v.last_lat, lng: v.last_lng, recorded_at: dt(v.last_location_at)}
    else
      nil
    end
  end

  defp dt(nil), do: nil
  defp dt(%DateTime{} = dt), do: DateTime.to_iso8601(dt)

  defp parse_int(nil, d), do: d
  defp parse_int(s, d) do
    case Integer.parse(to_string(s)) do
      {n, ""} when n > 0 -> n
      _ -> d
    end
  end
end
