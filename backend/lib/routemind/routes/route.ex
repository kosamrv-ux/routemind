defmodule Routemind.Routes.Route do
  @moduledoc """
  Ecto schema for the `routes` table.

  A Route represents a planned dispatch event — a set of stops to be visited
  by one or more vehicles on a specific date. Routes move through a lifecycle:

    draft → optimizing → ready → dispatched → in_progress → completed
                                             ↘ cancelled

  The optimization step is async (handled by OptimizeRouteJob). Once
  `status = ready`, the route has computed `route_segments` with planned
  arrival/departure times.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  @valid_statuses ~w(draft optimizing ready dispatched in_progress completed cancelled)
  @terminal_statuses ~w(completed cancelled)

  schema "routes" do
    field :name, :string
    field :status, :string, default: "draft"
    field :planned_date, :date
    field :optimization_job_id, :string
    field :solver_status, :string
    field :solve_time_ms, :integer
    field :total_stops, :integer, default: 0
    field :total_distance_m, :integer
    field :total_duration_s, :integer
    field :total_demand_kg, :decimal
    field :dispatched_at, :utc_datetime_usec
    field :completed_at, :utc_datetime_usec
    field :archived_at, :utc_datetime_usec
    field :optimization_error_count, :integer, default: 0
    field :metadata, :map, default: %{}

    belongs_to :fleet, Routemind.Fleets.Fleet
    belongs_to :created_by, Routemind.Auth.User, foreign_key: :created_by_id

    has_many :segments, Routemind.Routes.RouteSegment, foreign_key: :route_id

    timestamps()
  end

  def create_changeset(route, attrs) do
    route
    |> cast(attrs, ~w(fleet_id created_by_id name planned_date metadata)a)
    |> validate_required(~w(fleet_id planned_date)a)
    |> validate_planned_date()
    |> foreign_key_constraint(:fleet_id)
    |> foreign_key_constraint(:created_by_id)
  end

  def optimization_changeset(route, attrs) do
    route
    |> cast(attrs, ~w(status optimization_job_id solver_status solve_time_ms
                      total_stops total_distance_m total_duration_s total_demand_kg)a)
    |> validate_inclusion(:status, @valid_statuses)
  end

  def dispatch_changeset(route, attrs) do
    route
    |> cast(attrs, ~w(status dispatched_at)a)
    |> validate_transition(route.status, "dispatched")
    |> put_change(:dispatched_at, DateTime.utc_now())
  end

  def complete_changeset(route) do
    route
    |> change(%{status: "completed", completed_at: DateTime.utc_now()})
    |> validate_transition(route.status, "completed")
  end

  def cancel_changeset(route) do
    if route.status in @terminal_statuses do
      route
      |> change()
      |> add_error(:status, "cannot cancel a route that is already #{route.status}")
    else
      change(route, %{status: "cancelled"})
    end
  end

  def archive_changeset(route) do
    if is_nil(route.archived_at) do
      change(route, %{archived_at: DateTime.utc_now()})
    else
      route
      |> change()
      |> add_error(:archived_at, "route is already archived")
    end
  end

  def increment_error_count(route) do
    change(route, %{optimization_error_count: (route.optimization_error_count || 0) + 1})
  end

  @doc "Returns true if no further status changes are possible."
  def terminal?(%__MODULE__{status: status}), do: status in @terminal_statuses

  @doc "Returns true if the route has been soft-deleted."
  def archived?(%__MODULE__{archived_at: nil}), do: false
  def archived?(%__MODULE__{}), do: true

  defp validate_planned_date(changeset) do
    case get_change(changeset, :planned_date) do
      nil -> changeset
      date ->
        # Allow backdating by up to 1 day (time zone edge cases)
        if Date.compare(date, Date.add(Date.utc_today(), -1)) == :gt do
          changeset
        else
          add_error(changeset, :planned_date, "must be today or a future date")
        end
    end
  end

  defp validate_transition(changeset, from_status, to_status) do
    allowed_transitions = %{
      "draft"        => ~w(optimizing cancelled),
      "optimizing"   => ~w(ready draft cancelled),
      "ready"        => ~w(dispatched cancelled),
      "dispatched"   => ~w(in_progress cancelled),
      "in_progress"  => ~w(completed cancelled),
      "completed"    => [],
      "cancelled"    => []
    }

    if to_status in Map.get(allowed_transitions, from_status, []) do
      put_change(changeset, :status, to_status)
    else
      add_error(changeset, :status, "cannot transition from #{from_status} to #{to_status}")
    end
  end
end
