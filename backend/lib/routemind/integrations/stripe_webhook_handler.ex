defmodule Routemind.Integrations.StripeWebhookHandler do
  @moduledoc """
  Handles incoming Stripe webhook events for subscription lifecycle management.

  Events processed:
  - customer.subscription.created  → activate enterprise features
  - customer.subscription.updated  → update plan limits
  - customer.subscription.deleted  → downgrade org to starter
  - invoice.payment_failed         → send payment failure notification
  - invoice.payment_succeeded      → reset payment failure flags

  Signature verification uses the Stripe-Signature header (HMAC-SHA256).
  Webhook secret is per-endpoint and rotated quarterly.
  """

  require Logger

  alias Routemind.Repo
  alias Routemind.Organizations
  alias Routemind.Organizations.Organization

  import Ecto.Query

  @stripe_signing_secret_env "STRIPE_WEBHOOK_SECRET"
  @tolerance_seconds 300

  # ── Entry point ───────────────────────────────────────────────────────────

  @doc """
  Verify signature and dispatch the Stripe event.
  Called from StripeWebhookController before JSON decoding (raw body required).
  """
  def handle(raw_body, stripe_sig_header) do
    with :ok <- verify_signature(raw_body, stripe_sig_header),
         {:ok, event} <- Jason.decode(raw_body) do
      dispatch(event)
    else
      {:error, :invalid_signature} ->
        Logger.warning("[Stripe] webhook signature verification failed")
        {:error, :invalid_signature}

      {:error, reason} ->
        Logger.error("[Stripe] failed to parse webhook body: #{inspect(reason)}")
        {:error, :parse_error}
    end
  end

  # ── Event dispatch ────────────────────────────────────────────────────────

  defp dispatch(%{"type" => "customer.subscription.created", "data" => %{"object" => sub}}) do
    Logger.info("[Stripe] subscription.created customer=#{sub["customer"]}")
    apply_plan_from_subscription(sub)
  end

  defp dispatch(%{"type" => "customer.subscription.updated", "data" => %{"object" => sub}}) do
    Logger.info("[Stripe] subscription.updated customer=#{sub["customer"]} status=#{sub["status"]}")
    apply_plan_from_subscription(sub)
  end

  defp dispatch(%{"type" => "customer.subscription.deleted", "data" => %{"object" => sub}}) do
    Logger.info("[Stripe] subscription.deleted customer=#{sub["customer"]}")
    downgrade_org(sub["customer"])
  end

  defp dispatch(%{"type" => "invoice.payment_failed", "data" => %{"object" => inv}}) do
    Logger.warning("[Stripe] payment failed customer=#{inv["customer"]} amount=#{inv["amount_due"]}")
    flag_payment_failure(inv["customer"], inv["id"])
  end

  defp dispatch(%{"type" => "invoice.payment_succeeded", "data" => %{"object" => inv}}) do
    Logger.info("[Stripe] payment succeeded customer=#{inv["customer"]}")
    clear_payment_failure(inv["customer"])
  end

  defp dispatch(%{"type" => type}) do
    Logger.debug("[Stripe] unhandled event type: #{type}")
    :ok
  end

  # ── Business logic ────────────────────────────────────────────────────────

  defp apply_plan_from_subscription(%{"customer" => cust_id, "status" => status, "items" => items}) do
    plan = plan_from_stripe_items(items)

    with {:ok, org} <- find_org_by_stripe_customer(cust_id) do
      active = status in ["active", "trialing"]

      updates =
        if active do
          limits = plan_limits(plan)
          Map.merge(%{plan: plan}, limits)
        else
          %{plan: "starter", max_vehicles: 50, max_drivers: 100}
        end

      Organizations.update_organization(org, updates)
      Logger.info("[Stripe] org #{org.id} plan updated to #{plan} (active=#{active})")
      :ok
    end
  end

  defp downgrade_org(cust_id) do
    with {:ok, org} <- find_org_by_stripe_customer(cust_id) do
      Organizations.update_organization(org, %{
        plan: "starter",
        sso_enabled: false,
        max_vehicles: 50,
        max_drivers: 100
      })
      Logger.info("[Stripe] org #{org.id} downgraded to starter")
      :ok
    end
  end

  defp flag_payment_failure(cust_id, invoice_id) do
    with {:ok, org} <- find_org_by_stripe_customer(cust_id) do
      settings = Map.merge(org.settings || %{}, %{
        "payment_failed" => true,
        "failed_invoice_id" => invoice_id,
        "payment_failed_at" => DateTime.to_iso8601(DateTime.utc_now())
      })
      Organizations.update_organization(org, %{settings: settings})
      :ok
    end
  end

  defp clear_payment_failure(cust_id) do
    with {:ok, org} <- find_org_by_stripe_customer(cust_id) do
      settings =
        (org.settings || %{})
        |> Map.delete("payment_failed")
        |> Map.delete("failed_invoice_id")
        |> Map.delete("payment_failed_at")

      Organizations.update_organization(org, %{settings: settings})
      :ok
    end
  end

  # ── Helpers ───────────────────────────────────────────────────────────────

  defp find_org_by_stripe_customer(cust_id) do
    # Organizations store their Stripe customer ID in settings["stripe_customer_id"]
    case Repo.one(
      from o in Organization,
        where: fragment("settings->>'stripe_customer_id' = ?", ^cust_id),
        limit: 1
    ) do
      nil ->
        Logger.warning("[Stripe] no org found for customer #{cust_id}")
        {:error, :not_found}
      org ->
        {:ok, org}
    end
  end

  defp plan_from_stripe_items(%{"data" => items}) do
    items
    |> Enum.find_value("starter", fn %{"price" => %{"lookup_key" => key}} ->
      cond do
        String.contains?(key || "", "enterprise") -> "enterprise"
        String.contains?(key || "", "growth") -> "growth"
        true -> nil
      end
    end)
  end

  defp plan_limits("enterprise"), do: %{max_vehicles: 10_000, max_drivers: 50_000}
  defp plan_limits("growth"), do: %{max_vehicles: 500, max_drivers: 1_000}
  defp plan_limits(_), do: %{max_vehicles: 50, max_drivers: 100}

  defp verify_signature(payload, sig_header) do
    secret = System.get_env(@stripe_signing_secret_env, "")

    parts =
      sig_header
      |> String.split(",")
      |> Enum.map(&String.split(&1, "="))
      |> Map.new(fn [k | rest] -> {k, Enum.join(rest, "=")} end)

    ts = Map.get(parts, "t", "0")
    v1 = Map.get(parts, "v1", "")

    signed_payload = "#{ts}.#{payload}"

    expected =
      :crypto.mac(:hmac, :sha256, secret, signed_payload)
      |> Base.encode16(case: :lower)

    age = System.system_time(:second) - String.to_integer(ts)

    cond do
      age > @tolerance_seconds ->
        {:error, :timestamp_too_old}
      not Plug.Crypto.secure_compare(expected, v1) ->
        {:error, :invalid_signature}
      true ->
        :ok
    end
  end
end
