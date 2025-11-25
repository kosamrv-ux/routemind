defmodule RoutemindWeb.RouteController do
  @moduledoc """
  REST controller for route lifecycle management.

  Handles route creation, optimization submission, dispatch, segment queries,
  and terminal state transitions. Route optimization is always async — the
  controller enqueues an Oban job and returns 202 Accepted immediately.
  """

  use RoutemindWeb, :controller

  alias Routemind.Routes
  alias RoutemindWeb.RouteJSON

  action_fallback RoutemindWeb.FallbackController

  @doc "GET /api/v1/routes"
  def index(conn, params) do
    fleet_id = conn.assigns.fleet_id
    status = Map.get(params, "filter[status]")
    planned_date = parse_date(Map.get(params, "filter[planned_date]"))
    {page, per_page} = parse_pagination(params)

    routes = Routes.list_routes(fleet_id,
      status: status,
      planned_date: planned_date,
      page: page,
      per_page: per_page
    )

    total = Routes.count_routes(fleet_id, status: status, planned_date: planned_date)

    render(conn, :index,
      routes: routes,
      meta: %{
        total_count: total,
        page: page,
        per_page: per_page,
        total_pages: ceil(total / per_page)
      }
    )
  end

  @doc "GET /api/v1/routes/:id"
  def show(conn, %{"id" => id}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, route} <- Routes.get_route(fleet_id, id) do
      render(conn, :show, route: route)
    end
  end

  @doc """
  POST /api/v1/routes/optimize

  Creates a draft route and enqueues the optimizer job.
  Returns 202 Accepted with the new route_id so the client can
  subscribe to WebSocket events for completion notification.
  """
  def optimize(conn, %{"route" => route_params}) do
    fleet_id = conn.assigns.fleet_id
    user_id = conn.assigns.current_user.id

    with {:ok, route} <- Routes.create_and_optimize(fleet_id, user_id, route_params) do
      conn
      |> put_status(:accepted)
      |> render(:show, route: route)
    end
  end

  @doc "GET /api/v1/routes/:id/segments"
  def segments(conn, %{"route_id" => route_id}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, route} <- Routes.get_route_with_stops(route_id) do
      if route.fleet_id != fleet_id do
        {:error, :not_found}
      else
        render(conn, :segments, segments: route.segments)
      end
    end
  end

  @doc "POST /api/v1/routes/:id/dispatch"
  def dispatch(conn, %{"route_id" => route_id, "vehicle_id" => vehicle_id, "driver_id" => driver_id}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, route} <- Routes.get_route(fleet_id, route_id),
         {:ok, dispatched} <- Routes.dispatch_route(route, vehicle_id, driver_id) do
      render(conn, :show, route: dispatched)
    end
  end

  def dispatch(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{errors: [%{code: "BAD_REQUEST", message: "vehicle_id and driver_id are required"}]})
  end

  @doc "POST /api/v1/routes/:id/complete"
  def complete(conn, %{"route_id" => route_id}) do
    fleet_id = conn.assigns.fleet_id

    with {:ok, route} <- Routes.get_route(fleet_id, route_id),
         {:ok, completed} <- route |> Routemind.Routes.Route.complete_changeset() |> Routemind.Repo.update() do
      render(conn, :show, route: completed)
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────────

  defp parse_pagination(params) do
    page = max(String.to_integer(params["page"] || "1"), 1)
    per_page = min(String.to_integer(params["per_page"] || "25"), 100)
    {page, per_page}
  end

  defp parse_date(nil), do: nil
  defp parse_date(str) do
    case Date.from_iso8601(str) do
      {:ok, date} -> date
      _ -> nil
    end
  end
end
