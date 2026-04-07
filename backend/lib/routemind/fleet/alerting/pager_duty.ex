defmodule Routemind.Alerting.PagerDuty do
  @moduledoc """
  PagerDuty Events API v2 client for operational alerting.

  Used by:
    - DeadLetterSweepWorker: optimization failures stuck > 60 min
    - RoutemindWeb.ErrorTracker: repeated 5xx errors above threshold
    - Future: proactive SLO burn-rate alerting

  Incidents are deduplicated by routing_key + dedup_key to prevent
  alert storms. The dedup_key is "{source}:{identifier}" so the same
  root cause doesn't open multiple incidents.

  All calls are fire-and-forget (no retry on failure). If PagerDuty is
  unreachable, the alert is logged at :error level. The monitoring system
  (PromEx + CloudWatch) serves as a backup alerting channel.
  """

  require Logger
  use Tesla

  @pagerduty_events_url "https://events.pagerduty.com/v2/enqueue"

  plug Tesla.Middleware.JSON
  plug Tesla.Middleware.Timeout, timeout: 5_000

  @type severity :: :critical | :error | :warning | :info

  @spec trigger_incident(keyword()) :: :ok | {:error, term()}
  def trigger_incident(opts) do
    key = Application.get_env(:routemind, :pagerduty_key)

    if is_nil(key) do
      Logger.debug("PagerDuty: no key configured, skipping alert", summary: opts[:summary])
      :ok
    else
      payload = build_payload(key, opts)
      do_trigger(payload, opts)
    end
  end

  @spec resolve_incident(String.t(), String.t()) :: :ok | {:error, term()}
  def resolve_incident(routing_key, dedup_key) do
    key = Application.get_env(:routemind, :pagerduty_key)
    if key do
      payload = %{
        routing_key: key,
        dedup_key: dedup_key,
        event_action: "resolve"
      }
      case post(@pagerduty_events_url, payload) do
        {:ok, %{status: 202}} -> :ok
        {:ok, %{status: status}} -> {:error, {:http, status}}
        {:error, reason} -> {:error, reason}
      end
    else
      :ok
    end
  end

  defp build_payload(routing_key, opts) do
    severity = opts[:severity] || :error
    source   = opts[:source]   || "routemind"
    summary  = opts[:summary]  || "Routemind operational alert"
    details  = opts[:details]  || %{}

    dedup_key = Keyword.get(opts, :dedup_key,
      "#{source}:#{:erlang.phash2(summary)}"
    )

    %{
      routing_key: routing_key,
      dedup_key: dedup_key,
      event_action: "trigger",
      payload: %{
        summary: summary,
        severity: to_string(severity),
        source: source,
        timestamp: DateTime.utc_now() |> DateTime.to_iso8601(),
        custom_details: Map.merge(details, %{
          environment: Application.get_env(:routemind, :env, "unknown"),
          service: "routemind-backend"
        })
      }
    }
  end

  defp do_trigger(payload, opts) do
    case post(@pagerduty_events_url, payload) do
      {:ok, %{status: 202}} ->
        Logger.info("PagerDuty incident triggered", summary: opts[:summary])
        :ok

      {:ok, %{status: status, body: body}} ->
        Logger.error("PagerDuty trigger failed",
          status: status,
          body: inspect(body),
          summary: opts[:summary]
        )
        {:error, {:http, status}}

      {:error, reason} ->
        Logger.error("PagerDuty unreachable",
          reason: inspect(reason),
          summary: opts[:summary]
        )
        {:error, reason}
    end
  end
end
