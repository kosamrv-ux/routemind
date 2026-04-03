defmodule Routemind.Webhooks.WebhookSigner do
  @moduledoc """
  HMAC-SHA256 webhook payload signing with dual-key rotation support.

  Each outbound webhook payload is signed with the fleet's webhook signing
  secret. The signature is included in the `X-Routemind-Signature-256` header
  as `sha256=<hex_digest>`.

  Dual-key rotation:
  During secret rotation, the system accepts two active keys simultaneously
  (primary and previous). Outbound signatures use the primary key. Inbound
  signature verification accepts either key during the 24-hour rotation window.
  This allows zero-downtime secret rotation without breaking customer webhook
  consumers who haven't yet updated their verification logic.

  Signature format follows GitHub's webhook signature convention:
    X-Routemind-Signature-256: sha256=<64-char hex digest>

  Verification example (customer side):
    import hmac, hashlib
    sig = hmac.new(secret.encode(), payload_bytes, hashlib.sha256).hexdigest()
    assert hmac.compare_digest(sig, received_sig.replace("sha256=", ""))
  """

  require Logger

  @signature_header "x-routemind-signature-256"
  @timestamp_header "x-routemind-timestamp"
  @tolerance_seconds 300  # 5 minutes replay protection window

  @doc """
  Sign a webhook payload. Returns headers map with signature and timestamp.
  """
  def sign_payload(payload_json, signing_key) when is_binary(signing_key) do
    timestamp = :os.system_time(:second)
    # Include timestamp in signed content to prevent replay attacks
    signed_content = "#{timestamp}.#{payload_json}"
    signature = compute_signature(signed_content, signing_key)

    %{
      @signature_header => "sha256=#{signature}",
      @timestamp_header => to_string(timestamp),
      "content-type" => "application/json"
    }
  end

  @doc """
  Verify an inbound webhook signature (for webhook re-delivery validation).

  Checks:
    1. Timestamp is within @tolerance_seconds (replay protection)
    2. Signature matches (using constant-time comparison)
    3. Tries primary key first, then previous key (during rotation window)
  """
  def verify_signature(payload_json, received_sig, timestamp_str, keys) when is_list(keys) do
    with {:ok, timestamp} <- parse_timestamp(timestamp_str),
         :ok <- check_timestamp_freshness(timestamp) do
      signed_content = "#{timestamp}.#{payload_json}"
      expected_sig = "sha256=" <> compute_signature(signed_content, List.first(keys))

      # Try all provided keys (supports dual-key rotation)
      valid? = Enum.any?(keys, fn key ->
        candidate = "sha256=" <> compute_signature(signed_content, key)
        Plug.Crypto.secure_compare(candidate, received_sig)
      end)

      if valid? do
        :ok
      else
        {:error, :signature_mismatch}
      end
    end
  end

  def verify_signature(payload_json, received_sig, timestamp_str, key) when is_binary(key) do
    verify_signature(payload_json, received_sig, timestamp_str, [key])
  end

  # ── Private ───────────────────────────────────────────────────────────────

  defp compute_signature(content, key) do
    :crypto.mac(:hmac, :sha256, key, content)
    |> Base.encode16(case: :lower)
  end

  defp parse_timestamp(str) when is_binary(str) do
    case Integer.parse(str) do
      {ts, ""} -> {:ok, ts}
      _ -> {:error, :invalid_timestamp}
    end
  end
  defp parse_timestamp(_), do: {:error, :invalid_timestamp}

  defp check_timestamp_freshness(timestamp) do
    age_s = abs(:os.system_time(:second) - timestamp)
    if age_s <= @tolerance_seconds do
      :ok
    else
      {:error, {:timestamp_too_old, age_s}}
    end
  end
end
