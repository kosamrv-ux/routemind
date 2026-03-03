defmodule Routemind.Workers.DeadLetterSweepWorker do
  @moduledoc """
  Periodic sweep of discarded Oban jobs that require human attention.

  Runs every 15 minutes via Oban.Plugins.Cron. For each discarded job
  in the :optimize queue (route optimization failures), it:
    1. Marks the route status back to "draft" so dispatchers can retry
    2. Emits a PubSub event so the dispatch UI shows an alert banner
    3. Sends a PagerDuty alert if the job has been discarded > 1 hour

  This pattern satisfies the at-least-once alerting guarantee described
  in ADR-007: even if the initial OptimizeRouteWorker exhausts retries
  silently, this sweep catches it within 15 minutes.
  """

  use Oban.Worker, queue: :default, max_attempts: 1
  import Ecto.Query

  require Logger
  alias Routemind.Repo
  alias Phoenix.PubSub

  @alert_threshold_minutes 60

  @impl Oban.Worker
  def perform(_job) do
    stale_cutoff = DateTime.add(DateTime.utc_now(), -@alert_threshold_minutes * 60, :second)

    discarded_jobs =
      from(j in Oban.Job,
        where: j.queue == "optimize",
        where: j.state == "discarded",
        where: j.attempted_at >= ^DateTime.add(DateTime.utc_now(), -7 * 24 * 3600, :second),
        select: %{id: j.id, args: j.args, errors: j.errors, attempted_at: j.attempted_at}
      )
      |> Repo.all()

    Enum.each(discarded_jobs, fn job ->
      route_id = job.args["route_id"]
      last_error = job.errors |> List.last() |> Map.get("error", "unknown")

      Logger.warning("Discarded optimization job detected",
        oban_job_id: job.id,
        route_id: route_id,
        last_error: last_error
      )

      # Revert route to draft so dispatcher can manually retry
      reset_route_to_draft(route_id, last_error)

      # Broadcast to fleet channel if fleet_id available
      if fleet_id = job.args["fleet_id"] do
        PubSub.broadcast(
          Routemind.PubSub,
          "fleet:#{fleet_id}",
          {:optimization_failed, %{route_id: route_id, reason: last_error}}
        )
      end

      # PagerDuty alert for jobs discarded > 1 hour ago
      if DateTime.compare(job.attempted_at, stale_cutoff) == :lt do
        maybe_alert_pagerduty(job, route_id, last_error)
      end
    end)

    :ok
  end

  defp reset_route_to_draft(nil, _reason), do: :ok
  defp reset_route_to_draft(route_id, reason) do
    case Routemind.Routes.mark_optimization_failed(route_id, reason) do
      {:ok, _} -> Logger.info("Route reset to draft", route_id: route_id)
      {:error, err} -> Logger.error("Failed to reset route", route_id: route_id, error: inspect(err))
    end
  end

  defp maybe_alert_pagerduty(job, route_id, reason) do
    # PagerDuty integration via Tesla — only in production
    if Application.get_env(:routemind, :pagerduty_key) do
      Logger.error("Alerting PagerDuty for stale failed optimization",
        oban_job_id: job.id,
        route_id: route_id,
        reason: reason
      )
      # Actual PD call handled by Routemind.Alerting.PagerDuty module
      Routemind.Alerting.PagerDuty.trigger_incident(
        summary: "Route optimization stuck: #{route_id}",
        severity: :error,
        source: "dead_letter_sweep",
        details: %{oban_job_id: job.id, last_error: reason}
      )
    end
  end
end
