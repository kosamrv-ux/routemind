defmodule RoutemindWeb.VehicleController do
  @moduledoc """
  REST controller for vehicle management and GPS queries.

  All routes are scoped to the authenticated user's fleet via the
  FleetScope plug — `conn.assigns.fleet_id` is guaranteed to be present
  and to match the authenticated JWT's fleet claim.
  """

  use RoutemindWeb, :controller

  alias Routemind.Vehicles
  alias Routemind.Fleet.VehicleProcess
  alias RoutemindWeb.VehicleJSON

  action_fallback RoutemindWeb.FallbackController

  @doc """
  GET /api/v1/vehicles

  Query params:
    - status: "available" | "in_transit" | "dispatched" | "maintenance"
    - page: integer (default 1)
    - per_page: integer (default 25, max 100)
  """
  def index(conn, params) do
    fleet_id = conn.assigns.fleet_id
    status = Map.get(params, "status")
    {page, per_page} = parse_pagination(params)

    vehicles = Vehicles.list_vehicles(fleet_id,
      status: status,
      limit: per_page,
      preload: [:current_driver]
    )

    render(conn, :index, vehicles: vehicles, page: page, per_page: per_page)
  end

  @doc """
  GET /api/v1/vehicles/:id

  Returns the vehicle with its current position enriched from the live
  VehicleProcess if the vehicle is active, falling back to the database
  last_position field.
  """
  def show(conn, %{"id" => id}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, vehicle} <- Vehicles.get_vehicle(fleet_id, id) do
      live_state = VehicleProcess.get_state(id)
      render(conn, :show, vehicle: vehicle, live_state: live_state)
    end
  end

  @doc """
  POST /api/v1/vehicles

  Registers a new vehicle in the fleet.
  """
  def create(conn, %{"vehicle" => vehicle_params}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, vehicle} <- Vehicles.create_vehicle(fleet_id, vehicle_params) do
      conn
      |> put_status(:created)
      |> put_resp_header("location", ~p"/api/v1/vehicles/#{vehicle.id}")
      |> render(:show, vehicle: vehicle, live_state: nil)
    end
  end

  @doc """
  PATCH /api/v1/vehicles/:id

  Updates mutable vehicle fields. VIN and fleet_id are immutable.
  """
  def update(conn, %{"id" => id, "vehicle" => vehicle_params}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, vehicle} <- Vehicles.get_vehicle(fleet_id, id),
         {:ok, updated} <- Vehicles.update_vehicle(vehicle, vehicle_params) do
      render(conn, :show, vehicle: updated, live_state: VehicleProcess.get_state(id))
    end
  end

  @doc """
  DELETE /api/v1/vehicles/:id

  Soft-deletes (retires) a vehicle. Returns 409 if the vehicle is
  currently on an active route.
  """
  def delete(conn, %{"id" => id}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, vehicle} <- Vehicles.get_vehicle(fleet_id, id),
         {:ok, _} <- Vehicles.retire_vehicle(vehicle) do
      send_resp(conn, :no_content, "")
    end
  end

  @doc """
  GET /api/v1/vehicles/:id/location

  Returns only the current position of a vehicle. Reads from VehicleProcess
  first (low latency) and falls back to the database last_position column.
  """
  def location(conn, %{"vehicle_id" => id}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, vehicle} <- Vehicles.get_vehicle(fleet_id, id) do
      position =
        case VehicleProcess.get_state(id) do
          nil ->
            %{
              vehicle_id: id,
              lat: get_lat(vehicle.last_position),
              lng: get_lng(vehicle.last_position),
              speed_kmh: nil,
              heading_deg: nil,
              route_status: "unknown",
              recorded_at: vehicle.last_gps_at,
              source: "database"
            }

          live ->
            %{
              vehicle_id: id,
              lat: get_lat(live.last_position),
              lng: get_lng(live.last_position),
              speed_kmh: live.speed_kmh,
              heading_deg: live.heading_deg,
              route_status: Atom.to_string(live.route_status),
              recorded_at: live.last_event_at,
              source: "live"
            }
        end

      render(conn, :location, position: position)
    end
  end

  @doc """
  GET /api/v1/vehicles/:id/track

  Returns a list of GPS positions within a time range.
  Query params: from= (ISO8601), to= (ISO8601)
  """
  def track(conn, %{"vehicle_id" => id} = params) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, _vehicle} <- Vehicles.get_vehicle(fleet_id, id),
         {:ok, from_dt} <- parse_datetime(params["from"]),
         {:ok, to_dt} <- parse_datetime(params["to"]) do
      track = Vehicles.get_vehicle_track(id, from_dt, to_dt)
      render(conn, :track, vehicle_id: id, track: track)
    end
  end

  @doc """
  GET /api/v1/vehicles/nearby

  Finds the nearest available vehicles to a coordinate pair.
  Query params: lat=, lng=, radius_m= (default 50000), limit= (default 5)
  """
  def nearby(conn, params) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, lat} <- parse_float(params["lat"]),
         {:ok, lng} <- parse_float(params["lng"]) do
      radius_m = String.to_integer(params["radius_m"] || "50000")
      limit = min(String.to_integer(params["limit"] || "5"), 20)

      results = Vehicles.nearby_available_vehicles(fleet_id, lat, lng,
        radius_m: radius_m,
        limit: limit
      )

      render(conn, :nearby, results: results)
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp parse_pagination(params) do
    page = max(String.to_integer(params["page"] || "1"), 1)
    per_page = min(String.to_integer(params["per_page"] || "25"), 100)
    {page, per_page}
  end

  defp parse_datetime(nil), do: {:error, :missing_parameter}
  defp parse_datetime(str) do
    case DateTime.from_iso8601(str) do
      {:ok, dt, _} -> {:ok, dt}
      {:error, _} -> {:error, {:invalid_datetime, str}}
    end
  end

  defp parse_float(nil), do: {:error, :missing_parameter}
  defp parse_float(str) do
    case Float.parse(str) do
      {f, ""} -> {:ok, f}
      _ -> {:error, {:invalid_float, str}}
    end
  end

  defp get_lat(nil), do: nil
  defp get_lat(%Geo.Point{coordinates: {_lng, lat}}), do: lat

  defp get_lng(nil), do: nil
  defp get_lng(%Geo.Point{coordinates: {lng, _lat}}), do: lng
end
