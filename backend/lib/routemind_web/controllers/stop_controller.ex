defmodule RoutemindWeb.StopController do
  @moduledoc "REST controller for stop management and geospatial search."

  use RoutemindWeb, :controller

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Stops.Stop

  action_fallback RoutemindWeb.FallbackController

  def index(conn, params) do
    fleet_id = conn.assigns.fleet_id
    page = max(String.to_integer(params["page"] || "1"), 1)
    per_page = min(String.to_integer(params["per_page"] || "25"), 100)
    stop_type = params["filter[type]"]

    query =
      from(s in Stop,
        where: s.fleet_id == ^fleet_id,
        order_by: [asc: s.name]
      )

    query = if stop_type, do: where(query, [s], s.stop_type == ^stop_type), else: query

    stops =
      query
      |> offset(^((page - 1) * per_page))
      |> limit(^per_page)
      |> Repo.all()

    total = query |> select([s], count(s.id)) |> Repo.one() || 0

    render(conn, :index,
      stops: stops,
      meta: %{total_count: total, page: page, per_page: per_page, total_pages: ceil(total / per_page)}
    )
  end

  def show(conn, %{"id" => id}) do
    fleet_id = conn.assigns.fleet_id

    case Repo.get_by(Stop, id: id, fleet_id: fleet_id) do
      nil -> {:error, :not_found}
      stop -> render(conn, :show, stop: stop)
    end
  end

  def create(conn, %{"stop" => stop_params}) do
    fleet_id = conn.assigns.fleet_id

    # Parse lat/lng from params and build geometry
    attrs = build_stop_attrs(stop_params, fleet_id)

    case %Stop{} |> Stop.create_changeset(attrs) |> Repo.insert() do
      {:ok, stop} ->
        conn
        |> put_status(:created)
        |> render(:show, stop: stop)

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update(conn, %{"id" => id, "stop" => stop_params}) do
    fleet_id = conn.assigns.fleet_id

    with stop when not is_nil(stop) <- Repo.get_by(Stop, id: id, fleet_id: fleet_id) do
      case stop |> Stop.update_changeset(stop_params) |> Repo.update() do
        {:ok, updated} -> render(conn, :show, stop: updated)
        {:error, changeset} -> {:error, changeset}
      end
    else
      nil -> {:error, :not_found}
    end
  end

  def delete(conn, %{"id" => id}) do
    fleet_id = conn.assigns.fleet_id

    case Repo.get_by(Stop, id: id, fleet_id: fleet_id) do
      nil ->
        {:error, :not_found}

      stop ->
        # Check if stop is referenced by active route segments
        active_count =
          from(rs in Routemind.Routes.RouteSegment,
            join: r in Routemind.Routes.Route, on: rs.route_id == r.id,
            where: rs.to_stop_id == ^id or rs.from_stop_id == ^id,
            where: r.status in ["dispatched", "in_progress"]
          )
          |> Repo.aggregate(:count, :id)

        if active_count > 0 do
          conn
          |> put_status(:conflict)
          |> json(%{errors: [%{code: "CONFLICT", message: "Stop is referenced by an active route"}]})
        else
          Repo.delete!(stop)
          send_resp(conn, :no_content, "")
        end
    end
  end

  @doc "GET /api/v1/stops/search — spatial search by address text or proximity"
  def search(conn, params) do
    fleet_id = conn.assigns.fleet_id
    q = params["q"]
    lat = parse_float(params["lat"])
    lng = parse_float(params["lng"])
    radius_m = String.to_integer(params["radius_m"] || "5000")

    stops =
      cond do
        q && byte_size(q) > 1 ->
          # Trigram text search on name and address
          from(s in Stop,
            where: s.fleet_id == ^fleet_id,
            where:
              fragment("? % ?", s.name, ^q) or
              fragment("? % ?", s.address_line1, ^q),
            limit: 20
          )
          |> Repo.all()

        lat && lng ->
          # Spatial proximity search
          from(s in Stop,
            where: s.fleet_id == ^fleet_id,
            where:
              fragment(
                "ST_DWithin(?::geography, ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography, ?)",
                s.location, ^lng, ^lat, ^radius_m
              ),
            order_by:
              fragment(
                "? <-> ST_SetSRID(ST_MakePoint(?, ?), 4326)",
                s.location, ^lng, ^lat
              ),
            limit: 10
          )
          |> Repo.all()

        true ->
          []
      end

    render(conn, :index, stops: stops, meta: %{total_count: length(stops), page: 1, per_page: 20, total_pages: 1})
  end

  defp build_stop_attrs(params, fleet_id) do
    lat = parse_float(params["lat"])
    lng = parse_float(params["lng"])

    base = Map.put(params, "fleet_id", fleet_id)

    if lat && lng do
      Map.put(base, "location", %Geo.Point{coordinates: {lng, lat}, srid: 4326})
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
