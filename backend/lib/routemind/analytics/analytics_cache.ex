defmodule Routemind.Analytics.AnalyticsCache do
  @moduledoc """
  Cache facade for expensive analytics queries.

  Analytics queries involve PostGIS spatial aggregations and multi-table
  JOINs across the gps_events partition table. Benchmarks on a 90-day
  dataset:
    - Daily on-time rate by fleet: 1.2 s (PostGIS distance calculations)
    - Weekly cost summary: 850 ms (multi-route JOIN + aggregation)
    - Driver scorecard batch: 2.4 s for 30 drivers

  Strategy: serve from cache with 5-minute TTL. Invalidate eagerly when
  routes complete (the primary event that changes aggregates). Cache is
  keyed by (fleet_id, metric, date_range) so partial invalidation is
  possible without flushing the entire fleet namespace.
  """

  alias Routemind.{Cache, Analytics}
  alias Routemind.Cache.KeyBuilder

  @daily_ttl_s 5 * 60
  @weekly_ttl_s 5 * 60
  @scorecard_ttl_s 5 * 60

  @doc "Fetch daily fleet performance summary, computing on cache miss."
  def daily_summary(fleet_id, date) do
    key = KeyBuilder.analytics_daily(fleet_id, date)

    Cache.fetch(key, @daily_ttl_s, fn ->
      Analytics.compute_daily_summary(fleet_id, date)
    end)
  end

  @doc "Fetch weekly KPI rollup."
  def weekly_summary(fleet_id, year, week) do
    iso_week = "#{year}-W#{String.pad_leading(to_string(week), 2, "0")}"
    key = KeyBuilder.analytics_weekly(fleet_id, iso_week)

    Cache.fetch(key, @weekly_ttl_s, fn ->
      Analytics.compute_weekly_summary(fleet_id, year, week)
    end)
  end

  @doc "Fetch driver scorecard for a period (e.g. '2026-03', '2026-W10')."
  def driver_scorecard(fleet_id, driver_id, period) do
    key = KeyBuilder.driver_scorecard(fleet_id, driver_id, period)

    Cache.fetch(key, @scorecard_ttl_s, fn ->
      Analytics.compute_driver_scorecard(fleet_id, driver_id, period)
    end)
  end

  @doc "Invalidate all analytics keys for a fleet on a given date."
  def invalidate_for_date(fleet_id, date) do
    # Delete daily key and all weekly keys that might include this date
    Cache.delete(KeyBuilder.analytics_daily(fleet_id, date))
    {year, week} = :calendar.iso_week_number(Date.to_erl(date))
    iso_week = "#{year}-W#{String.pad_leading(to_string(week), 2, "0")}"
    Cache.delete(KeyBuilder.analytics_weekly(fleet_id, iso_week))
  end

  @doc "Invalidate all driver scorecard keys when a route completes."
  def invalidate_driver_scorecards(fleet_id) do
    Cache.delete_pattern("#{KeyBuilder.fleet_prefix(fleet_id)}:driver:*:scorecard:*")
  end
end
