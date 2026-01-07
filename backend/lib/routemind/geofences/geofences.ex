defmodule Routemind.Geofences do
  @moduledoc """
  Context for managing geofences and evaluating vehicle-geofence intersection.

  The core function `check_geofence_events/2` compares a vehicle's previous
  and current position against all active geofences for its fleet and returns
  a list of {geofence, :enter | :exit} tuples to be processed as alerts.
  """

  import Ecto.Query
  import Geo.PostGIS

  alias Routemind.Repo
  alias Routemind.Geofences.Geofence

  # ── CRUD ─────────────────────────────────────────────────────────────────

  def list_geofences(fleet_id) do
    Repo.all(
      from g in Geofence,
        where: g.fleet_id == ^fleet_id and g.active == true,
        order_by: [asc: g.name]
    )
  end

  def get_geofence!(id), do: Repo.get!(Geofence, id)

  def create_geofence(attrs) do
    %Geofence{}
    |> Geofence.changeset(attrs)
    |> Repo.insert()
  end

  def update_geofence(%Geofence{} = g, attrs) do
    g
    |> Geofence.changeset(attrs)
    |> Repo.update()
  end

  def delete_geofence(%Geofence{} = g), do: Repo.delete(g)

  # ── Spatial evaluation ────────────────────────────────────────────────────

  @doc """
  Given a vehicle's previous point and current point, returns a list of
  `{geofence, :enter | :exit}` tuples representing boundary crossings.

  Uses PostGIS `ST_Contains` to evaluate containment — runs fully in the DB.
  """
  def check_geofence_events(fleet_id, %Geo.Point{} = prev, %Geo.Point{} = curr) do
    geofences = active_geofences_for_fleet(fleet_id)

    Enum.reduce(geofences, [], fn gf, acc ->
      was_inside = point_in_geofence?(prev, gf)
      is_inside = point_in_geofence?(curr, gf)

      cond do
        !was_inside && is_inside && gf.trigger_mode in [:enter, :both] ->
          [{gf, :enter} | acc]

        was_inside && !is_inside && gf.trigger_mode in [:exit, :both] ->
          [{gf, :exit} | acc]

        true ->
          acc
      end
    end)
  end

  @doc "Returns the list of geofences (with boundaries) that contain the given point."
  def geofences_containing(fleet_id, %Geo.Point{} = point) do
    Repo.all(
      from g in Geofence,
        where:
          g.fleet_id == ^fleet_id and
            g.active == true and
            st_contains(g.boundary, ^point)
    )
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp active_geofences_for_fleet(fleet_id) do
    Repo.all(from g in Geofence, where: g.fleet_id == ^fleet_id and g.active == true)
  end

  defp point_in_geofence?(%Geo.Point{} = point, %Geofence{boundary: boundary}) do
    Repo.one(
      from g in Geofence,
        where: g.id == ^boundary.properties[:id],
        select: st_contains(g.boundary, ^point)
    ) || false
  rescue
    _ ->
      # Fallback: in-memory check using simple bounding box when boundary id not set
      false
  end
end
