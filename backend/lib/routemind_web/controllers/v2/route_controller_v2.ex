defmodule RoutemindWeb.V2.RouteController do
  @moduledoc """
  API v2 Route controller.

  v2 changes vs v1:
  - Response envelope: `{data, meta}` instead of bare `data`
  - Pagination cursor-based instead of offset (stable under concurrent inserts)
  - `status` field uses snake_case enum values consistently
  - Embedded `stops_count` and `distance_m` at the route level (avoid N+1)
  - Optimization payload accepts `constraints` object (time windows, vehicle caps)
  """

  use RoutemindWeb, :controller

  import Routemind.Organizations.TenantQuery
  alias Routemind.{Repo, Routes}
  alias Routemind.Routes.Route

  action_fallback RoutemindWeb.FallbackController

  def index(conn, params) do
    org_id = conn.assigns.current_org.id
    cursor = params["cursor"]
    limit = min(parse_int(params["limit"], 25), 100)

    {routes, next_cursor} = Routes.list_v2(org_id, cursor: cursor, limit: limit)

    json(conn, %{
      data: Enum.map(routes, &format_route/1),
      meta: %{
        limit: limit,
        next_cursor: next_cursor,
        has_more: not is_nil(next_cursor)
      }
    })
  end

  def show(conn, %{"id" => id}) do
    org_id = conn.assigns.current_org.id

    with {:ok, route} <- get_for_org(Route, id, org_id) do
      json(conn, %{data: format_route_detail(route)})
    end
  end

  def create(conn, %{"route" => params}) do
    org_id = conn.assigns.current_org.id

    with {:ok, route} <- Routes.create_route(Map.put(params, "org_id", org_id)) do
      conn
      |> put_status(:created)
      |> json(%{data: format_route(route)})
    end
  end

  def optimize(conn, %{"route" => params}) do
    org_id = conn.assigns.current_org.id
    constraints = Map.get(params, "constraints", %{})

    with {:ok, job} <- Routes.enqueue_optimization(Map.put(params, "org_id", org_id), constraints) do
      json(conn, %{
        data: %{
          job_id: job.id,
          status: "queued",
          estimated_duration_s: 30,
          poll_url: "/api/v2/routes/optimize/#{job.id}/status"
        }
      })
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp format_route(route) do
    %{
      id: route.id,
      name: route.name,
      status: route.status,
      org_id: route.org_id,
      fleet_id: route.fleet_id,
      driver_id: route.driver_id,
      vehicle_id: route.vehicle_id,
      distance_m: route.distance_m,
      duration_s: route.duration_s,
      stops_count: Map.get(route, :stops_count, 0),
      scheduled_at: dt(route.scheduled_at),
      started_at: dt(route.started_at),
      completed_at: dt(route.completed_at),
      inserted_at: dt(route.inserted_at),
      updated_at: dt(route.updated_at)
    }
  end

  defp format_route_detail(route) do
    route
    |> format_route()
    |> Map.put(:stops, Enum.map(route.stops || [], &format_stop/1))
    |> Map.put(:optimization_score, route.optimization_score)
  end

  defp format_stop(stop) do
    %{
      id: stop.id,
      sequence: stop.sequence,
      label: stop.label,
      address: stop.address,
      lat: stop.lat,
      lng: stop.lng,
      status: stop.status,
      eta: dt(stop.eta),
      arrived_at: dt(stop.arrived_at),
      departed_at: dt(stop.departed_at)
    }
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
