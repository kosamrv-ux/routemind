defmodule RoutemindWeb.FleetController do
  @moduledoc """
  REST controller for fleet management.

  Provides current fleet context retrieval and settings update.
  Fleet creation happens out-of-band (admin tooling / signup flow).
  """

  use RoutemindWeb, :controller

  alias Routemind.Repo
  alias Routemind.Fleets.Fleet

  action_fallback RoutemindWeb.FallbackController

  @doc "GET /api/v1/fleet — return the authenticated fleet's profile"
  def show(conn, _params) do
    fleet = Repo.get!(Fleet, conn.assigns.fleet_id)
    render(conn, :show, fleet: fleet)
  end

  @doc "PATCH /api/v1/fleet — update fleet settings and depot location"
  def update(conn, %{"fleet" => fleet_params}) do
    fleet = Repo.get!(Fleet, conn.assigns.fleet_id)

    # Only admins may update fleet settings
    if conn.assigns.current_user.role != "admin" do
      {:error, :forbidden}
    else
      attrs = build_fleet_attrs(fleet_params)

      case fleet |> Fleet.update_changeset(attrs) |> Repo.update() do
        {:ok, updated} -> render(conn, :show, fleet: updated)
        {:error, changeset} -> {:error, changeset}
      end
    end
  end

  defp build_fleet_attrs(params) do
    lat = parse_float(params["depot_lat"])
    lng = parse_float(params["depot_lng"])

    base = Map.drop(params, ["depot_lat", "depot_lng"])

    if lat && lng do
      Map.put(base, "depot_location", %Geo.Point{coordinates: {lng, lat}, srid: 4326})
    else
      base
    end
  end

  defp parse_float(nil), do: nil
  defp parse_float(str) when is_binary(str) do
    case Float.parse(str) do
      {f, ""} -> f
      _ -> nil
    end
  end
  defp parse_float(n) when is_number(n), do: n * 1.0
end
