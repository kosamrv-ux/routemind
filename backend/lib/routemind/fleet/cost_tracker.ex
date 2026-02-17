defmodule Routemind.Fleet.CostTracker do
  @moduledoc """
  Fleet cost tracking — records and aggregates operational expenses.

  Tracks:
    - Fuel consumption (gallons/liters) and cost per route
    - Driver labor cost (hours × rate)
    - Maintenance costs per vehicle
    - Total cost per stop / per km

  Cost data is entered manually by fleet managers (or imported from
  telematics integrations) and stored in the `route_costs` table.
  The analytics dashboard surfaces cost efficiency trends.
  """

  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Routemind.Repo

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "route_costs" do
    field :fuel_liters, :decimal
    field :fuel_cost_usd, :decimal
    field :labor_hours, :decimal
    field :labor_cost_usd, :decimal
    field :toll_cost_usd, :decimal
    field :other_cost_usd, :decimal
    field :notes, :string
    field :currency, :string, default: "USD"

    belongs_to :route, Routemind.Route
    belongs_to :fleet, Routemind.Fleet.Fleet

    timestamps()
  end

  def changeset(cost, attrs) do
    cost
    |> cast(attrs, [
      :fuel_liters,
      :fuel_cost_usd,
      :labor_hours,
      :labor_cost_usd,
      :toll_cost_usd,
      :other_cost_usd,
      :notes,
      :currency,
      :route_id,
      :fleet_id
    ])
    |> validate_required([:route_id, :fleet_id])
    |> validate_number(:fuel_liters, greater_than_or_equal_to: 0)
    |> validate_number(:fuel_cost_usd, greater_than_or_equal_to: 0)
    |> validate_number(:labor_hours, greater_than_or_equal_to: 0)
    |> unique_constraint(:route_id)
  end

  def create(attrs) do
    %__MODULE__{}
    |> changeset(attrs)
    |> Repo.insert()
  end

  @doc "Calculate total route cost including all components."
  def total_cost(%__MODULE__{} = c) do
    [c.fuel_cost_usd, c.labor_cost_usd, c.toll_cost_usd, c.other_cost_usd]
    |> Enum.reject(&is_nil/1)
    |> Enum.reduce(Decimal.new(0), &Decimal.add/2)
  end

  @doc "Calculate cost per km for a route."
  def cost_per_km(%__MODULE__{} = cost, route) do
    total = total_cost(cost)
    dist = Decimal.new("#{route.total_distance_km || 1}")
    Decimal.div(total, dist) |> Decimal.round(2)
  end

  @doc "Cost per stop for a completed route."
  def cost_per_stop(%__MODULE__{} = cost, stop_count) when stop_count > 0 do
    total = total_cost(cost)
    Decimal.div(total, Decimal.new(stop_count)) |> Decimal.round(2)
  end

  @doc "Fleet cost summary for a date range."
  def fleet_cost_summary(fleet_id, from_date, to_date) do
    Repo.one(
      from c in __MODULE__,
        join: r in Routemind.Route, on: c.route_id == r.id,
        where:
          c.fleet_id == ^fleet_id and
            r.completed_at >= ^DateTime.new!(from_date, ~T[00:00:00]) and
            r.completed_at <= ^DateTime.new!(to_date, ~T[23:59:59]),
        select: %{
          total_fuel_usd: sum(c.fuel_cost_usd),
          total_labor_usd: sum(c.labor_cost_usd),
          total_toll_usd: sum(c.toll_cost_usd),
          total_other_usd: sum(c.other_cost_usd),
          total_fuel_liters: sum(c.fuel_liters),
          total_labor_hours: sum(c.labor_hours),
          route_count: count(c.id)
        }
    )
  end

  @doc "Most expensive routes in a fleet over the last N days."
  def top_cost_routes(fleet_id, limit \\ 10, days \\ 30) do
    since = DateTime.add(DateTime.utc_now(), -days * 86_400, :second)

    Repo.all(
      from c in __MODULE__,
        join: r in Routemind.Route, on: c.route_id == r.id,
        where: c.fleet_id == ^fleet_id and r.completed_at >= ^since,
        order_by: [
          desc: fragment("? + ? + ? + ?",
            coalesce(c.fuel_cost_usd, 0),
            coalesce(c.labor_cost_usd, 0),
            coalesce(c.toll_cost_usd, 0),
            coalesce(c.other_cost_usd, 0))
        ],
        limit: ^limit,
        select: %{
          route_id: r.id,
          route_name: r.name,
          completed_at: r.completed_at,
          total_distance_km: r.total_distance_km,
          fuel_cost_usd: c.fuel_cost_usd,
          labor_cost_usd: c.labor_cost_usd,
          total_cost: fragment("COALESCE(?, 0) + COALESCE(?, 0) + COALESCE(?, 0) + COALESCE(?, 0)",
            c.fuel_cost_usd, c.labor_cost_usd, c.toll_cost_usd, c.other_cost_usd)
        }
    )
  end
end
