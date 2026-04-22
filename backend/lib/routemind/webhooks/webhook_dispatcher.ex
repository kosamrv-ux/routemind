defmodule Routemind.Webhooks.WebhookDispatcher do
  @moduledoc """
  Delivers webhook events to subscriber endpoints.

  Dispatching is fire-and-forget via Oban workers so HTTP latency
  doesn't block the caller.  Each delivery attempt is logged to
  webhook_deliveries for the audit trail / retry UI.

  Retry policy: exponential backoff, max 5 attempts over ~4 hours.
  After 5 consecutive failures on a subscription, it is auto-disabled
  and the org is notified via email.
  """

  require Logger

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Webhooks.{WebhookSubscription, WebhookDelivery}

  @max_failures 5
  @timeout_ms 10_000
  @signing_algorithm "sha256"

  @doc "Enqueue webhook deliveries for an event to all matching org subscriptions."
  def dispatch(org_id, event_type, payload) when is_binary(org_id) and is_binary(event_type) do
    subscriptions =
      WebhookSubscription
      |> where([s], s.org_id == ^org_id and s.active == true)
      |> where([s], ^event_type in s.events)
      |> Repo.all()

    Enum.each(subscriptions, fn sub ->
      Routemind.Workers.WebhookDeliveryWorker.enqueue(sub.id, event_type, payload)
    end)

    {:ok, length(subscriptions)}
  end

  @doc "Perform a webhook delivery. Called by WebhookDeliveryWorker."
  def deliver(subscription_id, event_type, payload) do
    sub = Repo.get!(WebhookSubscription, subscription_id)

    body = Jason.encode!(%{
      id: Ecto.UUID.generate(),
      event: event_type,
      created_at: DateTime.utc_now() |> DateTime.to_iso8601(),
      data: payload
    })

    sig = compute_signature(sub.secret, body)

    case http_post(sub.url, body, sig) do
      {:ok, status} when status in 200..299 ->
        record_delivery(sub, event_type, body, status, nil)
        reset_failure_count(sub)
        :ok

      {:ok, status} ->
        reason = "unexpected HTTP #{status}"
        record_delivery(sub, event_type, body, status, reason)
        maybe_disable_subscription(sub)
        {:error, reason}

      {:error, reason} ->
        record_delivery(sub, event_type, body, 0, inspect(reason))
        maybe_disable_subscription(sub)
        {:error, reason}
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp http_post(url, body, signature) do
    headers = [
      {"content-type", "application/json"},
      {"x-routemind-signature", "#{@signing_algorithm}=#{signature}"},
      {"x-routemind-timestamp", to_string(System.system_time(:second))},
      {"user-agent", "Routemind-Webhooks/1.0"}
    ]

    case Req.post(url, body: body, headers: headers, receive_timeout: @timeout_ms) do
      {:ok, %{status: status}} -> {:ok, status}
      {:error, _} = err -> err
    end
  end

  defp compute_signature(secret, body) do
    :crypto.mac(:hmac, :sha256, secret, body)
    |> Base.encode16(case: :lower)
  end

  defp record_delivery(sub, event_type, body, status, error) do
    %WebhookDelivery{}
    |> WebhookDelivery.changeset(%{
      subscription_id: sub.id,
      org_id: sub.org_id,
      event_type: event_type,
      request_body: body,
      response_status: status,
      error: error,
      delivered_at: if(is_nil(error), do: DateTime.utc_now(), else: nil)
    })
    |> Repo.insert(on_conflict: :nothing)
  end

  defp reset_failure_count(sub) do
    Repo.update_all(
      from(s in WebhookSubscription, where: s.id == ^sub.id),
      set: [failure_count: 0, last_triggered_at: DateTime.utc_now(), last_error: nil]
    )
  end

  defp maybe_disable_subscription(sub) do
    new_count = sub.failure_count + 1

    updates =
      if new_count >= @max_failures do
        Logger.warning("[WebhookDispatcher] disabling subscription #{sub.id} after #{new_count} failures")
        [failure_count: new_count, active: false]
      else
        [failure_count: new_count]
      end

    Repo.update_all(
      from(s in WebhookSubscription, where: s.id == ^sub.id),
      set: updates
    )
  end
end
