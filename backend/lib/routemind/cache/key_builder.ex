defmodule Routemind.Cache.KeyBuilder do
  @moduledoc """
  Canonical cache key construction for all Routemind domains.

  Key format: rm:{version}:{fleet_id}:{domain}:{sub_key}

  Version prefix ("v1") allows instant global cache busting by bumping
  the module attribute and redeploying — no Redis FLUSHDB required.

  All keys are lowercase and use colon separators for Redis key-space
  notifications and pattern matching.
  """

  @version "v1"
  @prefix "rm:#{@version}"

  # ── Fleet-level keys ─────────────────────────────────────────────────────────

  def fleet_prefix(fleet_id), do: "#{@prefix}:#{fleet_id}"

  def fleet_summary(fleet_id),
    do: "#{fleet_prefix(fleet_id)}:fleet:summary"

  def fleet_vehicles(fleet_id),
    do: "#{fleet_prefix(fleet_id)}:fleet:vehicles"

  def fleet_drivers(fleet_id),
    do: "#{fleet_prefix(fleet_id)}:fleet:drivers"

  # ── Route keys ───────────────────────────────────────────────────────────────

  def route_prefix(fleet_id, route_id),
    do: "#{fleet_prefix(fleet_id)}:route:#{route_id}"

  def route_list(fleet_id, status, page),
    do: "#{fleet_prefix(fleet_id)}:routes:#{status || "all"}:p#{page}"

  def route_with_stops(fleet_id, route_id),
    do: "#{route_prefix(fleet_id, route_id)}:with_stops"

  # ── Vehicle keys ─────────────────────────────────────────────────────────────

  def vehicle_position(fleet_id, vehicle_id),
    do: "#{fleet_prefix(fleet_id)}:vehicle:#{vehicle_id}:position"

  def vehicle_positions_all(fleet_id),
    do: "#{fleet_prefix(fleet_id)}:vehicles:positions"

  # ── Driver keys ──────────────────────────────────────────────────────────────

  def driver_scorecard(fleet_id, driver_id, period),
    do: "#{fleet_prefix(fleet_id)}:driver:#{driver_id}:scorecard:#{period}"

  def driver_hos(fleet_id, driver_id),
    do: "#{fleet_prefix(fleet_id)}:driver:#{driver_id}:hos"

  # ── ETA keys ─────────────────────────────────────────────────────────────────

  def route_etas(fleet_id, route_id),
    do: "#{route_prefix(fleet_id, route_id)}:etas"

  def stop_eta(fleet_id, route_id, stop_id),
    do: "#{route_prefix(fleet_id, route_id)}:stop:#{stop_id}:eta"

  # ── Analytics keys ───────────────────────────────────────────────────────────

  def analytics_daily(fleet_id, date),
    do: "#{fleet_prefix(fleet_id)}:analytics:daily:#{Date.to_iso8601(date)}"

  def analytics_weekly(fleet_id, iso_week),
    do: "#{fleet_prefix(fleet_id)}:analytics:weekly:#{iso_week}"

  def cost_summary(fleet_id, period),
    do: "#{fleet_prefix(fleet_id)}:costs:#{period}"

  # ── Rate limit keys ──────────────────────────────────────────────────────────

  def rate_limit_ip(ip, bucket),
    do: "#{@prefix}:rl:ip:#{ip}:#{bucket}"

  def rate_limit_user(user_id, bucket),
    do: "#{@prefix}:rl:user:#{user_id}:#{bucket}"

  def rate_limit_fleet(fleet_id, bucket),
    do: "#{@prefix}:rl:fleet:#{fleet_id}:#{bucket}"
end
