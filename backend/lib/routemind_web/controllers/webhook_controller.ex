defmodule RoutemindWeb.WebhookController do
  use RoutemindWeb, :controller

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Webhooks.{WebhookSubscription, WebhookDelivery}

  action_fallback RoutemindWeb.FallbackController

  def index(conn, _params) do
    org_id = conn.assigns.current_org.id

    subscriptions =
      WebhookSubscription
      |> where([s], s.org_id == ^org_id)
      |> order_by([s], s.inserted_at)
      |> Repo.all()

    json(conn, %{data: Enum.map(subscriptions, &format_subscription/1)})
  end

  def create(conn, %{"webhook" => params}) do
    org_id = conn.assigns.current_org.id

    attrs = Map.put(params, "org_id", org_id)

    case %WebhookSubscription{} |> WebhookSubscription.changeset(attrs) |> Repo.insert() do
      {:ok, sub} ->
        conn |> put_status(:created) |> json(%{data: format_subscription(sub)})

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def delete(conn, %{"id" => id}) do
    org_id = conn.assigns.current_org.id

    case Repo.get_by(WebhookSubscription, id: id, org_id: org_id) do
      nil ->
        {:error, :not_found}

      sub ->
        Repo.delete(sub)
        send_resp(conn, :no_content, "")
    end
  end

  def deliveries(conn, %{"id" => id} = params) do
    org_id = conn.assigns.current_org.id
    limit = min(parse_int(params["limit"], 50), 200)

    case Repo.get_by(WebhookSubscription, id: id, org_id: org_id) do
      nil ->
        {:error, :not_found}

      _sub ->
        deliveries =
          WebhookDelivery
          |> where([d], d.subscription_id == ^id)
          |> order_by([d], desc: d.inserted_at)
          |> limit(^limit)
          |> Repo.all()

        json(conn, %{data: Enum.map(deliveries, &format_delivery/1)})
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp format_subscription(sub) do
    %{
      id: sub.id,
      url: sub.url,
      events: sub.events,
      active: sub.active,
      description: sub.description,
      failure_count: sub.failure_count,
      last_triggered_at: dt(sub.last_triggered_at),
      last_error: sub.last_error,
      inserted_at: dt(sub.inserted_at)
    }
  end

  defp format_delivery(d) do
    %{
      id: d.id,
      event_type: d.event_type,
      response_status: d.response_status,
      error: d.error,
      delivered_at: dt(d.delivered_at),
      inserted_at: dt(d.inserted_at)
    }
  end

  defp dt(nil), do: nil
  defp dt(%DateTime{} = dt), do: DateTime.to_iso8601(dt)

  defp parse_int(nil, d), do: d
  defp parse_int(s, d) do
    case Integer.parse(to_string(s)) do
      {n, ""} when n > 0 -> n
      _ -> d
    end
  end
end
