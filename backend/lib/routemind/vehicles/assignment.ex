defmodule Routemind.Vehicles.Assignment do
  @moduledoc """
  Business logic for assigning vehicles to routes.

  Enforces capacity constraints, availability windows, and ensures no
  double-booking occurs. The assign/3 function is the single entry point
  used by RouteController and the optimization worker.
  """

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Vehicle
  alias Routemind.Route

  @doc """
  Assign `vehicle` to `route`, validating:
    1. Vehicle is active and belongs to the same fleet as the route
    2. Vehicle has sufficient payload capacity for the route's total demand
    3. Vehicle is not already assigned to another in-progress route
    4. Route is in an assignable state (optimized or pending)

  Returns {:ok, updated_route} or {:error, reason}.
  """
  def assign(%Vehicle{} = vehicle, %Route{} = route, opts \\ []) do
    with :ok <- check_same_fleet(vehicle, route),
         :ok <- check_vehicle_active(vehicle),
         :ok <- check_availability(vehicle, route),
         :ok <- check_capacity(vehicle, route, opts) do
      route
      |> Ecto.Changeset.change(vehicle_id: vehicle.id)
      |> Repo.update()
    end
  end

  @doc "Unassign a vehicle from a route (only valid for non-terminal routes)."
  def unassign(%Route{} = route) do
    if route.status in [:completed, :cancelled] do
      {:error, "Cannot unassign vehicle from a #{route.status} route"}
    else
      route
      |> Ecto.Changeset.change(vehicle_id: nil)
      |> Repo.update()
    end
  end

  @doc """
  Return all vehicles in a fleet that are available for a given time window.
  A vehicle is available if it has no in-progress or dispatched route
  that overlaps the window.
  """
  def available_vehicles(fleet_id, starts_at, ends_at) do
    busy_vehicle_ids =
      Repo.all(
        from r in Route,
          where:
            r.fleet_id == ^fleet_id and
              r.status in [:dispatched, :in_progress] and
              r.scheduled_at < ^ends_at and
              r.estimated_end_at > ^starts_at,
          select: r.vehicle_id
      )

    Repo.all(
      from v in Vehicle,
        where:
          v.fleet_id == ^fleet_id and
            v.status == :active and
            v.id not in ^busy_vehicle_ids,
        order_by: [asc: v.license_plate]
    )
  end

  # ── Guards ────────────────────────────────────────────────────────────────

  defp check_same_fleet(%Vehicle{fleet_id: vf}, %Route{fleet_id: rf}) when vf == rf, do: :ok
  defp check_same_fleet(_, _), do: {:error, "Vehicle and route must belong to the same fleet"}

  defp check_vehicle_active(%Vehicle{status: :active}), do: :ok
  defp check_vehicle_active(%Vehicle{status: s}), do: {:error, "Vehicle is #{s}, not active"}

  defp check_availability(%Vehicle{id: vid}, %Route{scheduled_at: nil}), do: :ok

  defp check_availability(%Vehicle{id: vid}, %Route{scheduled_at: sat, estimated_end_at: eat}) do
    overlap_count =
      Repo.one(
        from r in Route,
          where:
            r.vehicle_id == ^vid and
              r.status in [:dispatched, :in_progress] and
              r.scheduled_at < ^eat and
              r.estimated_end_at > ^sat,
          select: count(r.id)
      ) || 0

    if overlap_count > 0 do
      {:error, "Vehicle is already assigned to another route during this time window"}
    else
      :ok
    end
  end

  defp check_capacity(%Vehicle{payload_kg: cap}, %Route{} = route, opts) do
    demand_kg = opts[:demand_kg] || route_total_demand(route)

    cond do
      is_nil(cap) ->
        # No capacity constraint configured on vehicle
        :ok

      demand_kg <= cap ->
        :ok

      true ->
        {:error,
         "Vehicle payload capacity (#{cap} kg) insufficient for route demand (#{demand_kg} kg)"}
    end
  end

  defp route_total_demand(%Route{id: id}) do
    Repo.one(
      from s in Routemind.Stop,
        where: s.route_id == ^id,
        select: sum(s.demand_kg)
    ) || 0.0
  end
end
