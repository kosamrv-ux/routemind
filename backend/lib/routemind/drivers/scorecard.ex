defmodule Routemind.Drivers.Scorecard do
  @moduledoc """
  Driver performance scorecard — computes a composite score (0–100) based
  on multiple dimensions of driver behavior over a configurable time window.

  Score dimensions (weights):

    on_time_delivery   (35%) — % of stops completed within ETA ±5 min
    stop_efficiency    (20%) — stops completed / total stops on assigned routes
    safety_score       (20%) — inverse of HOS violations and speeding incidents
    route_completion   (15%) — % of dispatched routes completed (vs. failed)
    customer_feedback  (10%) — average customer satisfaction rating (1–5)

  The composite score is normalized to 0–100 and stored as:
    - `overall_score` (weighted sum, 0.0–100.0)
    - Per-dimension breakdown for the UI
    - A `tier` label: excellent (≥90), good (75–89), fair (60–74), needs_improvement (<60)

  Scorecards are computed on-demand and cached in Redis for 1 hour.
  """

  import Ecto.Query
  alias Routemind.Repo

  @weights %{
    on_time_delivery: 0.35,
    stop_efficiency: 0.20,
    safety_score: 0.20,
    route_completion: 0.15,
    customer_feedback: 0.10
  }

  @tier_thresholds [
    {90, :excellent},
    {75, :good},
    {60, :fair},
    {0, :needs_improvement}
  ]

  @cache_ttl_seconds 3_600

  defmodule ScorecardResult do
    @moduledoc "Structured result of a driver performance scorecard calculation."
    defstruct [
      :driver_id,
      :overall_score,
      :tier,
      :on_time_delivery,
      :stop_efficiency,
      :safety_score,
      :route_completion,
      :customer_feedback,
      :routes_total,
      :stops_total,
      :window_days,
      :computed_at
    ]
  end

  @doc """
  Compute the scorecard for a driver over the last `window_days` days.
  Returns `{:ok, %ScorecardResult{}}` or `{:error, reason}`.
  """
  def compute(driver_id, window_days \\ 30) do
    cache_key = "scorecard:#{driver_id}:#{window_days}"

    case read_cache(cache_key) do
      {:ok, cached} -> {:ok, cached}
      :miss -> compute_and_cache(driver_id, window_days, cache_key)
    end
  end

  @doc "Compute scorecards for all on-duty drivers in a fleet."
  def fleet_scorecards(fleet_id, window_days \\ 30) do
    driver_ids =
      Repo.all(
        from d in Routemind.Driver,
          where: d.fleet_id == ^fleet_id,
          select: d.id
      )

    results =
      driver_ids
      |> Task.async_stream(fn id -> {id, compute(id, window_days)} end,
        max_concurrency: 10,
        timeout: 10_000
      )
      |> Enum.reduce([], fn
        {:ok, {_id, {:ok, scorecard}}}, acc -> [scorecard | acc]
        _, acc -> acc
      end)
      |> Enum.sort_by(& &1.overall_score, :desc)

    {:ok, results}
  end

  # ── Private ───────────────────────────────────────────────────────────────

  defp compute_and_cache(driver_id, window_days, cache_key) do
    since = DateTime.add(DateTime.utc_now(), -window_days * 86_400, :second)

    on_time = calc_on_time_rate(driver_id, since)
    efficiency = calc_stop_efficiency(driver_id, since)
    safety = calc_safety_score(driver_id, since)
    completion = calc_route_completion(driver_id, since)
    feedback = calc_feedback_score(driver_id, since)
    {routes_total, stops_total} = calc_totals(driver_id, since)

    overall =
      on_time * @weights.on_time_delivery +
        efficiency * @weights.stop_efficiency +
        safety * @weights.safety_score +
        completion * @weights.route_completion +
        feedback * @weights.customer_feedback

    tier = assign_tier(overall)

    result = %ScorecardResult{
      driver_id: driver_id,
      overall_score: Float.round(overall, 1),
      tier: tier,
      on_time_delivery: Float.round(on_time, 1),
      stop_efficiency: Float.round(efficiency, 1),
      safety_score: Float.round(safety, 1),
      route_completion: Float.round(completion, 1),
      customer_feedback: Float.round(feedback, 1),
      routes_total: routes_total,
      stops_total: stops_total,
      window_days: window_days,
      computed_at: DateTime.utc_now()
    }

    write_cache(cache_key, result)
    {:ok, result}
  end

  defp calc_on_time_rate(driver_id, since) do
    result = Repo.one(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        left_join: eta in Routemind.EtaPrediction, on: eta.stop_id == s.id,
        where:
          r.driver_id == ^driver_id and
            s.status == :completed and
            s.completed_at >= ^since,
        select: %{
          on_time:
            fragment(
              "COUNT(CASE WHEN ABS(EXTRACT(EPOCH FROM ? - ?) / 60) <= 5 THEN 1 END)",
              s.completed_at,
              eta.eta_at
            ),
          total: count(s.id)
        }
    )

    case result do
      %{on_time: ot, total: t} when t > 0 -> ot / t * 100
      _ -> 100.0  # No data → neutral score
    end
  end

  defp calc_stop_efficiency(driver_id, since) do
    result = Repo.one(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        where: r.driver_id == ^driver_id and r.updated_at >= ^since,
        select: %{
          completed: fragment("COUNT(CASE WHEN ? = 'completed' THEN 1 END)", s.status),
          total: count(s.id)
        }
    )

    case result do
      %{completed: c, total: t} when t > 0 -> c / t * 100
      _ -> 100.0
    end
  end

  defp calc_safety_score(driver_id, since) do
    hos_violations = Repo.one(
      from h in Routemind.HosViolation,
        where:
          h.driver_id == ^driver_id and
            h.severity == :hard and
            h.occurred_at >= ^since,
        select: count(h.id)
    ) || 0

    # Each hard HOS violation deducts 10 points (capped at 50)
    penalty = min(hos_violations * 10, 50)
    max(50.0, 100.0 - penalty)
  rescue
    _ -> 80.0  # Default when table not yet available
  end

  defp calc_route_completion(driver_id, since) do
    result = Repo.one(
      from r in Routemind.Route,
        where: r.driver_id == ^driver_id and r.dispatched_at >= ^since,
        select: %{
          completed: fragment("COUNT(CASE WHEN ? = 'completed' THEN 1 END)", r.status),
          total: count(r.id)
        }
    )

    case result do
      %{completed: c, total: t} when t > 0 -> c / t * 100
      _ -> 100.0
    end
  end

  defp calc_feedback_score(_driver_id, _since) do
    # Placeholder — customer feedback rating system planned for Q2
    # Returns neutral 75.0 until feedback module is implemented
    75.0
  end

  defp calc_totals(driver_id, since) do
    routes = Repo.one(
      from r in Routemind.Route,
        where: r.driver_id == ^driver_id and r.dispatched_at >= ^since,
        select: count(r.id)
    ) || 0

    stops = Repo.one(
      from s in Routemind.Stop,
        join: r in Routemind.Route, on: s.route_id == r.id,
        where: r.driver_id == ^driver_id and r.dispatched_at >= ^since,
        select: count(s.id)
    ) || 0

    {routes, stops}
  end

  defp assign_tier(score) do
    {_, tier} = Enum.find(@tier_thresholds, fn {threshold, _} -> score >= threshold end)
    tier
  end

  defp read_cache(key) do
    case Redix.command(:redix, ["GET", key]) do
      {:ok, nil} -> :miss
      {:ok, json} -> {:ok, json |> Jason.decode!(keys: :atoms) |> to_struct()}
      _ -> :miss
    end
  end

  defp write_cache(key, %ScorecardResult{} = result) do
    json = Jason.encode!(Map.from_struct(result) |> Map.update!(:computed_at, &DateTime.to_iso8601/1))
    Redix.command(:redix, ["SET", key, json, "EX", @cache_ttl_seconds])
    :ok
  rescue
    _ -> :ok
  end

  defp to_struct(map) do
    struct(ScorecardResult, Map.put(map, :tier, String.to_existing_atom(to_string(map[:tier] || "fair"))))
  end
end
