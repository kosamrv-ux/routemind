defmodule RoutemindWeb.GeofenceController do
  @moduledoc """
  REST endpoints for fleet geofence management.

  GET    /api/v1/geofences          — list fleet geofences
  POST   /api/v1/geofences          — create geofence (fleet_admin only)
  GET    /api/v1/geofences/:id      — show geofence
  PUT    /api/v1/geofences/:id      — update geofence
  DELETE /api/v1/geofences/:id      — delete geofence
  GET    /api/v1/geofences/check    — check which geofences contain a point
  """

  use RoutemindWeb, :controller
  action_fallback RoutemindWeb.FallbackController

  alias Routemind.Geofences

  def index(conn, _params) do
    fleet_id = conn.assigns.current_user.fleet_id
    geofences = Geofences.list_geofences(fleet_id)
    json(conn, %{data: Enum.map(geofences, &render_geofence/1)})
  end

  def create(conn, params) do
    fleet_id = conn.assigns.current_user.fleet_id
    attrs = Map.merge(params, %{"fleet_id" => fleet_id})

    with {:ok, geofence} <- Geofences.create_geofence(attrs) do
      conn
      |> put_status(:created)
      |> json(%{data: render_geofence(geofence)})
    end
  end

  def show(conn, %{"id" => id}) do
    geofence = Geofences.get_geofence!(id)
    json(conn, %{data: render_geofence(geofence)})
  end

  def update(conn, %{"id" => id} = params) do
    geofence = Geofences.get_geofence!(id)

    with {:ok, updated} <- Geofences.update_geofence(geofence, params) do
      json(conn, %{data: render_geofence(updated)})
    end
  end

  def delete(conn, %{"id" => id}) do
    geofence = Geofences.get_geofence!(id)

    with {:ok, _} <- Geofences.delete_geofence(geofence) do
      send_resp(conn, :no_content, "")
    end
  end

  @doc "GET /api/v1/geofences/check?lat=40.7128&lng=-74.0060"
  def check(conn, %{"lat" => lat_str, "lng" => lng_str}) do
    fleet_id = conn.assigns.current_user.fleet_id
    lat = String.to_float(lat_str)
    lng = String.to_float(lng_str)
    point = %Geo.Point{coordinates: {lng, lat}, srid: 4326}

    containing = Geofences.geofences_containing(fleet_id, point)

    json(conn, %{
      data: %{
        point: %{lat: lat, lng: lng},
        geofences: Enum.map(containing, &render_geofence/1)
      }
    })
  end

  # ── Private ───────────────────────────────────────────────────────────────

  defp render_geofence(g) do
    %{
      id: g.id,
      fleet_id: g.fleet_id,
      name: g.name,
      description: g.description,
      trigger_mode: g.trigger_mode,
      active: g.active,
      boundary: Geo.JSON.encode!(g.boundary),
      metadata: g.metadata,
      inserted_at: g.inserted_at,
      updated_at: g.updated_at
    }
  end
end
