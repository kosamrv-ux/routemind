defmodule Routemind.Webhooks.WebhookWorker do
  @moduledoc """
  Oban worker for outbound webhook delivery.

  Sends HTTP POST requests to configured fleet webhook URLs when key events
  occur (route completed, vehicle off-route, driver alert, etc.).

  Retry policy: exponential backoff (5 attempts total).
  Failed webhooks are marked in the database for manual inspection.

  Payload format:
    {
      "event": "route.completed",
      "fleet_id": "uuid",
      "occurred_at": "2025-12-01T14:32:00Z",
      "data": { ... event-specific data ... }
    }

  Each payload is signed with HMAC-SHA256 using WEBHOOK_SIGNING_SECRET
  and sent in the X-RouteMind-Signature header for client verification.
  """

  use Oban.Worker, queue: :webhooks, max_attempts: 5

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"webhook_url" => url, "event" => event, "payload" => payload}}) do
    signature = sign_payload(Jason.encode!(payload))
    headers = [
      {"Content-Type", "application/json"},
      {"X-RouteMind-Event", event},
      {"X-RouteMind-Signature", "sha256=#{signature}"},
      {"User-Agent", "RouteMind-Webhooks/1.0"}
    ]

    case :hackney.post(url, headers, Jason.encode!(payload), []) do
      {:ok, status, _, _} when status in 200..299 ->
        Logger.info("Webhook delivered", event: event, url: url, status: status)
        :ok

      {:ok, status, _, _} when status in [408, 429, 500, 502, 503, 504] ->
        # Transient errors — retry
        {:error, "webhook returned #{status}"}

      {:ok, status, _, _} ->
        # Permanent client error (4xx other than 408/429) — don't retry
        Logger.warning("Webhook rejected by client", event: event, url: url, status: status)
        {:cancel, "client rejected webhook with #{status}"}

      {:error, reason} ->
        {:error, "network error: #{inspect(reason)}"}
    end
  end

  @doc "Enqueues a webhook delivery for a fleet event."
  def enqueue(fleet_id, event, data) do
    webhook_url = get_fleet_webhook_url(fleet_id)

    if webhook_url do
      %{
        webhook_url: webhook_url,
        event: event,
        payload: %{
          event: event,
          fleet_id: fleet_id,
          occurred_at: DateTime.utc_now() |> DateTime.to_iso8601(),
          data: data
        }
      }
      |> __MODULE__.new()
      |> Oban.insert()
    else
      :no_webhook_configured
    end
  end

  defp get_fleet_webhook_url(fleet_id) do
    # In production, this would query the fleet settings
    case Routemind.Repo.get(Routemind.Fleets.Fleet, fleet_id) do
      %{settings: %{"webhook_url" => url}} when is_binary(url) -> url
      _ -> nil
    end
  end

  defp sign_payload(payload_json) do
    secret = System.get_env("WEBHOOK_SIGNING_SECRET") || "dev_webhook_secret"
    :crypto.mac(:hmac, :sha256, secret, payload_json) |> Base.encode16(case: :lower)
  end
end
