defmodule Routemind.Routes.RouteQueries do
  @moduledoc """
  Extracted query helpers for the Routes context.

  Fixes production issue: newly-created orgs with no fleet returned 500 from
  the analytics aggregation query because the CTE assumed at least one fleet row.
  Added COALESCE defaults throughout and explicit empty-set handling.
  """

  import Ecto.Query
  alias Routemind.Repo

  @doc """
  Cursor-paginated route list for v2 API.
  Cursor is the base64-encoded inserted_at+id composite to ensure stable ordering.
  """
  def list_paginated(org_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 25)
    cursor = Keyword.get(opts, :cursor)
    status = Keyword.get(opts, :status)

    base =
      from r in Routemind.Routes.Route,
        where: r.org_id == ^org_id,
        order_by: [desc: r.inserted_at, desc: r.id]

    base = if status, do: where(base, [r], r.status == ^status), else: base

    base =
      if cursor do
        case decode_cursor(cursor) do
          {:ok, {dt, id}} ->
            where(base, [r],
              r.inserted_at < ^dt or (r.inserted_at == ^dt and r.id < ^id)
            )
          _ -> base
        end
      else
        base
      end

    routes =
      base
      |> limit(^(limit + 1))
      |> Repo.all()

    {items, has_more} =
      if length(routes) > limit do
        {Enum.take(routes, limit), true}
      else
        {routes, false}
      end

    next_cursor =
      if has_more do
        last = List.last(items)
        encode_cursor(last.inserted_at, last.id)
      else
        nil
      end

    {items, next_cursor}
  end

  @doc """
  Fleet summary aggregation — safe for orgs with zero routes or fleets.
  Previously crashed with division-by-zero when `total` was 0.
  """
  def fleet_summary(org_id, date_range \\ :today) do
    {start_dt, end_dt} = date_range_bounds(date_range)

    result =
      Repo.one(
        from r in Routemind.Routes.Route,
          where: r.org_id == ^org_id,
          where: r.inserted_at >= ^start_dt and r.inserted_at < ^end_dt,
          select: %{
            total: count(r.id),
            completed: count(r.id, filter: r.status == "completed"),
            failed: count(r.id, filter: r.status == "failed"),
            # COALESCE protects against null when total=0
            avg_duration_s:
              coalesce(avg(r.duration_s), 0),
            avg_distance_m:
              coalesce(avg(r.distance_m), 0)
          }
      )

    # on_time_pct: avoid division by zero for new orgs
    total = result.total
    completed = result.completed

    on_time_pct =
      if total > 0 do
        Float.round(completed / total * 100, 1)
      else
        nil
      end

    Map.put(result, :on_time_pct, on_time_pct)
  end

  # ── Cursor encoding ───────────────────────────────────────────────────────

  defp encode_cursor(%DateTime{} = dt, id) do
    data = "#{DateTime.to_iso8601(dt)}|#{id}"
    Base.url_encode64(data, padding: false)
  end

  defp decode_cursor(cursor) do
    with {:ok, data} <- Base.url_decode64(cursor, padding: false),
         [ts_str, id] <- String.split(data, "|", parts: 2),
         {:ok, dt, _} <- DateTime.from_iso8601(ts_str) do
      {:ok, {dt, id}}
    else
      _ -> {:error, :invalid_cursor}
    end
  end

  defp date_range_bounds(:today) do
    now = DateTime.utc_now()
    start = %{now | hour: 0, minute: 0, second: 0, microsecond: {0, 0}}
    {start, now}
  end

  defp date_range_bounds(:week) do
    now = DateTime.utc_now()
    days_ago_7 = DateTime.add(now, -7 * 86_400, :second)
    {days_ago_7, now}
  end
end
