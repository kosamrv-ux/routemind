defmodule RoutemindWeb.RouteJSON do
  @moduledoc "JSON serialization for Route resources."

  alias Routemind.Routes.Route
  alias Routemind.Routes.RouteSegment

  def index(%{routes: routes, meta: meta}) do
    %{data: Enum.map(routes, &summary/1), meta: meta}
  end

  def show(%{route: route}), do: %{data: detail(route)}

  def show(%{route: route, segments: segments}) do
    %{data: Map.put(detail(route), :segments, Enum.map(segments, &segment/1))}
  end

  def accepted(%{route_id: id, job_id: job_id}) do
    %{
      data: %{
        id: id,
        optimization_status: "queued",
        oban_job_id: job_id,
        message: "Optimization job accepted. Subscribe to fleet channel for live updates."
      }
    }
  end

  defp summary(%Route{} = r) do
    %{
      id: r.id,
      fleet_id: r.fleet_id,
      name: r.name,
      status: r.status,
      vehicle_id: r.vehicle_id,
      driver_id: r.driver_id,
      scheduled_date: r.scheduled_date,
      total_stops: r.total_stops,
      total_distance_m: r.total_distance_m,
      estimated_duration_s: r.estimated_duration_s,
      optimization_score: r.optimization_score,
      inserted_at: r.inserted_at
    }
  end

  defp detail(%Route{} = r) do
    Map.merge(summary(r), %{
      dispatcher_notes: r.dispatcher_notes,
      optimization_strategy: r.optimization_strategy,
      dispatched_at: r.dispatched_at,
      completed_at: r.completed_at,
      cancelled_at: r.cancelled_at,
      updated_at: r.updated_at
    })
  end

  defp segment(%RouteSegment{} = s) do
    %{
      id: s.id,
      sequence: s.sequence,
      from_stop_id: s.from_stop_id,
      to_stop_id: s.to_stop_id,
      status: s.status,
      distance_m: s.distance_m,
      planned_travel_time_s: s.planned_travel_time_s,
      planned_arrival_at: s.planned_arrival_at,
      actual_arrival_at: s.actual_arrival_at,
      actual_departure_at: s.actual_departure_at,
      skipped_at: s.skipped_at,
      skip_reason: s.skip_reason
    }
  end
end
