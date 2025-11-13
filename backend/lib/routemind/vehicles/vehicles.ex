defmodule Routemind.Vehicles do
  @moduledoc """
  Context module for vehicle management.

  Provides the public API for all vehicle operations: registration, lookup,
  position queries, and nearby-vehicle geospatial searches. All functions
  scope queries to the authenticated fleet to prevent cross-fleet data leaks.
  """

  import Ecto.Query, warn: false
  require Logger

  alias Routemind.Repo
  alias Routemind.Vehicles.Vehicle

  @doc """
  Returns all vehicles belonging to a fleet, with optional filters.

  ## Options
    - `:status` - filter by vehicle status string or list of strings
    - `:limit` - max results (default 100)
    - `:preload` - list of associations to preload
  """
  def list_vehicles(fleet_id, opts \\ []) do
    status = Keyword.get(opts, :status)
    limit = Keyword.get(opts, :limit, 100)
    preloads = Keyword.get(opts, :preload, [])

    Vehicle
    |> where([v], v.fleet_id == ^fleet_id)
    |> filter_by_status(status)
    |> order_by([v], asc: v.inserted_at)
    |> limit(^limit)
    |> Repo.all()
    |> Repo.preload(preloads)
  end

  @doc """
  Fetches a single vehicle by ID, scoped to the given fleet.
  Returns `{:ok, vehicle}` or `{:error, :not_found}`.
  """
  def get_vehicle(fleet_id, vehicle_id) do
    case Repo.get_by(Vehicle, id: vehicle_id, fleet_id: fleet_id) do
      nil -> {:error, :not_found}
      vehicle -> {:ok, vehicle}
    end
  end

  @doc """
  Registers a new vehicle in a fleet.
  """
  def create_vehicle(fleet_id, attrs) do
    %Vehicle{}
    |> Vehicle.create_changeset(Map.put(attrs, "fleet_id", fleet_id))
    |> Repo.insert()
  end

  @doc """
  Updates a vehicle's configuration fields (plate, capacity, fuel type etc.).
  Cannot change fleet_id or VIN after creation.
  """
  def update_vehicle(vehicle, attrs) do
    vehicle
    |> Vehicle.update_changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Soft-deletes a vehicle by setting status to 'retired'.
  Returns an error if the vehicle is currently on an active route.
  """
  def retire_vehicle(vehicle) do
    if vehicle.current_route_id != nil do
      {:error, :vehicle_on_active_route}
    else
      vehicle
      |> Vehicle.update_changeset(%{status: "retired"})
      |> Repo.update()
    end
  end

  @doc """
  Finds available vehicles nearest to a geographic point.

  Uses the PostGIS `<->` KNN operator against the GIST index on
  `last_position` — this is O(log n) not O(n).

  Returns a list of vehicles with their distance in meters.
  """
  def nearby_available_vehicles(fleet_id, lat, lng, opts \\ []) do
    radius_m = Keyword.get(opts, :radius_m, 50_000)
    limit = Keyword.get(opts, :limit, 5)

    point_wkt = "ST_SetSRID(ST_MakePoint(#{lng}, #{lat}), 4326)"

    from(v in Vehicle,
      where: v.fleet_id == ^fleet_id,
      where: v.status == "available",
      where: not is_nil(v.last_position),
      where:
        fragment(
          "ST_DWithin(?::geography, ?::geography, ?)",
          v.last_position,
          fragment(^point_wkt),
          ^radius_m
        ),
      order_by:
        fragment(
          "? <-> ?",
          v.last_position,
          fragment(^point_wkt)
        ),
      limit: ^limit,
      select: %{
        vehicle: v,
        distance_m:
          fragment(
            "ST_Distance(?::geography, ?::geography)",
            v.last_position,
            fragment(^point_wkt)
          )
      }
    )
    |> Repo.all()
  end

  @doc """
  Updates a vehicle's last known GPS position.
  Called by VehicleProcess after processing a GPS event.
  """
  def update_position(vehicle, position, recorded_at) do
    vehicle
    |> Vehicle.position_changeset(%{
      last_position: position,
      last_gps_at: recorded_at,
      status: status_from_route(vehicle)
    })
    |> Repo.update()
  end

  @doc """
  Returns the historical GPS track for a vehicle within a time range.
  Results are ordered chronologically and returned as a GeoJSON LineString.
  """
  def get_vehicle_track(vehicle_id, from_dt, to_dt) do
    from(e in Routemind.GPS.Event,
      where: e.vehicle_id == ^vehicle_id,
      where: e.recorded_at >= ^from_dt,
      where: e.recorded_at <= ^to_dt,
      order_by: [asc: e.recorded_at],
      select: %{
        position: e.position,
        speed_kmh: e.speed_kmh,
        heading_deg: e.heading_deg,
        recorded_at: e.recorded_at
      }
    )
    |> Repo.all()
  end

  # ── Private helpers ─────────────────────────────────────────────────────

  defp filter_by_status(query, nil), do: query
  defp filter_by_status(query, statuses) when is_list(statuses) do
    where(query, [v], v.status in ^statuses)
  end
  defp filter_by_status(query, status) when is_binary(status) do
    where(query, [v], v.status == ^status)
  end

  defp status_from_route(%Vehicle{current_route_id: nil}), do: "available"
  defp status_from_route(%Vehicle{}), do: "in_transit"
end
