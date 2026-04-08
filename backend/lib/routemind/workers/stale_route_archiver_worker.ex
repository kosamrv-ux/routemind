defmodule Routemind.Workers.StaleRouteArchiverWorker do
  @moduledoc """
  Oban worker that soft-archives completed and cancelled routes older than
  the configured retention window.

  Archives routes by setting archived_at to the current timestamp. Archived
  routes are excluded from the active route list queries (via partial index
  idx_routes_fleet_active WHERE archived_at IS NULL).

  Archiving is preferable to hard deletion because:
    - Foreign key constraints (stops, route_segments, audit_logs) make hard
      deletion require cascades that can be slow on large routes
    - Historical data is required for analytics and dispute resolution
    - Soft-delete is reversible (admin can un-archive)

  Retention policy:
    - Completed routes: archived after 90 days
    - Cancelled routes: archived after 30 days

  Runs nightly at 02:30 UTC (offset from partition maintenance at 02:00 to
  avoid DB contention).
  """

  use Oban.Worker, queue: :default, max_attempts: 1
  import Ecto.Query

  require Logger
  alias Routemind.{Repo, Routes}
  alias Routemind.Routes.Route

  @completed_retention_days 90
  @cancelled_retention_days 30

  @impl Oban.Worker
  def perform(_job) do
    completed_cutoff = Date.add(Date.utc_today(), -@completed_retention_days)
    cancelled_cutoff = Date.add(Date.utc_today(), -@cancelled_retention_days)
    now = DateTime.utc_now()

    {completed_count, _} =
      from(r in Route,
        where: r.status == "completed",
        where: r.planned_date <= ^completed_cutoff,
        where: is_nil(r.archived_at)
      )
      |> Repo.update_all(set: [archived_at: now])

    {cancelled_count, _} =
      from(r in Route,
        where: r.status == "cancelled",
        where: r.planned_date <= ^cancelled_cutoff,
        where: is_nil(r.archived_at)
      )
      |> Repo.update_all(set: [archived_at: now])

    total = completed_count + cancelled_count

    Logger.info("Route archiving complete",
      completed_archived: completed_count,
      cancelled_archived: cancelled_count,
      total: total,
      completed_cutoff: Date.to_string(completed_cutoff),
      cancelled_cutoff: Date.to_string(cancelled_cutoff)
    )

    :ok
  end
end
