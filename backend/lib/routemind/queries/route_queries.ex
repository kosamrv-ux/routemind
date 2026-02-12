defmodule Routemind.Queries.RouteQueries do
  @moduledoc """
  Composable Ecto query building blocks for Route queries.

  Replaces ad-hoc `from r in Route, where: ...` expressions that were
  duplicated across RouteController, Analytics, and FleetKpiWorker.

  Each function returns an Ecto.Query that can be piped into further
  refinements, or passed directly to Repo.all/one.

  Example:

      RouteQueries.base()
      |> RouteQueries.for_fleet(fleet_id)
      |> RouteQueries.with_status([:dispatched, :in_progress])
      |> RouteQueries.dispatched_after(~U[2026-01-01 00:00:00Z])
      |> Repo.all()
  """

  import Ecto.Query
  alias Routemind.Route

  @doc "Base query — all routes, no filters."
  def base, do: from(r in Route)

  @doc "Filter routes belonging to a specific fleet."
  def for_fleet(query \\ base(), fleet_id) do
    from r in query, where: r.fleet_id == ^fleet_id
  end

  @doc "Filter routes by one or more statuses."
  def with_status(query \\ base(), statuses) when is_list(statuses) do
    from r in query, where: r.status in ^statuses
  end

  def with_status(query, status), do: with_status(query, [status])

  @doc "Filter routes dispatched after a given datetime."
  def dispatched_after(query \\ base(), dt) do
    from r in query, where: r.dispatched_at >= ^dt
  end

  @doc "Filter routes dispatched before a given datetime."
  def dispatched_before(query \\ base(), dt) do
    from r in query, where: r.dispatched_at <= ^dt
  end

  @doc "Filter routes completed in a given datetime range."
  def completed_between(query \\ base(), from_dt, to_dt) do
    from r in query, where: r.completed_at >= ^from_dt and r.completed_at <= ^to_dt
  end

  @doc "Filter routes assigned to a specific vehicle."
  def for_vehicle(query \\ base(), vehicle_id) do
    from r in query, where: r.vehicle_id == ^vehicle_id
  end

  @doc "Filter routes assigned to a specific driver."
  def for_driver(query \\ base(), driver_id) do
    from r in query, where: r.driver_id == ^driver_id
  end

  @doc "Filter active routes (dispatched or in-progress)."
  def active(query \\ base()) do
    with_status(query, [:dispatched, :in_progress])
  end

  @doc "Preload stops and route segments."
  def with_stops(query \\ base()) do
    from r in query, preload: [stops: ^from(s in Routemind.Stop, order_by: [asc: s.sequence])]
  end

  @doc "Preload vehicle and driver associations."
  def with_assignments(query \\ base()) do
    from r in query, preload: [:vehicle, :driver]
  end

  @doc "Order by dispatch time descending (most recent first)."
  def most_recent(query \\ base()) do
    from r in query, order_by: [desc: coalesce(r.dispatched_at, r.inserted_at)]
  end

  @doc "Paginate with offset/limit."
  def paginate(query \\ base(), page, per_page \\ 20) do
    offset = (page - 1) * per_page
    from r in query, limit: ^per_page, offset: ^offset
  end

  @doc "Select only scalar columns (no preloads) for list views."
  def for_list(query \\ base()) do
    from r in query,
      select: %{
        id: r.id,
        name: r.name,
        status: r.status,
        fleet_id: r.fleet_id,
        vehicle_id: r.vehicle_id,
        driver_id: r.driver_id,
        dispatched_at: r.dispatched_at,
        completed_at: r.completed_at,
        total_distance_km: r.total_distance_km,
        inserted_at: r.inserted_at
      }
  end
end
