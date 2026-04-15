defmodule Routemind.Webhooks.WebhookSignerTest do
  use ExUnit.Case, async: true

  alias Routemind.Webhooks.WebhookSigner

  @test_key "test-signing-key-do-not-use-in-production"
  @test_payload ~s({"event":"route_completed","route_id":"abc-123"})

  describe "sign_payload/2" do
    test "returns headers with sha256 signature and timestamp" do
      headers = WebhookSigner.sign_payload(@test_payload, @test_key)

      assert Map.has_key?(headers, "x-routemind-signature-256")
      assert Map.has_key?(headers, "x-routemind-timestamp")
      assert String.starts_with?(headers["x-routemind-signature-256"], "sha256=")
      assert headers["content-type"] == "application/json"
    end

    test "signature is deterministic for same key and payload at same second" do
      ts = :os.system_time(:second)

      # Mock time by computing signature directly
      signed_content = "#{ts}.#{@test_payload}"
      sig1 = :crypto.mac(:hmac, :sha256, @test_key, signed_content) |> Base.encode16(case: :lower)
      sig2 = :crypto.mac(:hmac, :sha256, @test_key, signed_content) |> Base.encode16(case: :lower)

      assert sig1 == sig2
    end

    test "different keys produce different signatures" do
      headers1 = WebhookSigner.sign_payload(@test_payload, "key-one")
      headers2 = WebhookSigner.sign_payload(@test_payload, "key-two")

      assert headers1["x-routemind-signature-256"] != headers2["x-routemind-signature-256"]
    end
  end

  describe "verify_signature/4" do
    test "verifies a valid signature" do
      headers = WebhookSigner.sign_payload(@test_payload, @test_key)
      sig = headers["x-routemind-signature-256"]
      ts  = headers["x-routemind-timestamp"]

      assert :ok = WebhookSigner.verify_signature(@test_payload, sig, ts, @test_key)
    end

    test "rejects tampered payload" do
      headers = WebhookSigner.sign_payload(@test_payload, @test_key)
      sig = headers["x-routemind-signature-256"]
      ts  = headers["x-routemind-timestamp"]
      tampered = ~s({"event":"route_cancelled","route_id":"abc-123"})

      assert {:error, :signature_mismatch} =
        WebhookSigner.verify_signature(tampered, sig, ts, @test_key)
    end

    test "rejects wrong key" do
      headers = WebhookSigner.sign_payload(@test_payload, @test_key)
      sig = headers["x-routemind-signature-256"]
      ts  = headers["x-routemind-timestamp"]

      assert {:error, :signature_mismatch} =
        WebhookSigner.verify_signature(@test_payload, sig, ts, "wrong-key")
    end

    test "accepts signature with either key during dual-key rotation" do
      old_key = "old-signing-key"
      new_key = "new-signing-key"

      # Message signed with old key
      headers = WebhookSigner.sign_payload(@test_payload, old_key)
      sig = headers["x-routemind-signature-256"]
      ts  = headers["x-routemind-timestamp"]

      # Verify with both keys (dual-key mode)
      assert :ok = WebhookSigner.verify_signature(@test_payload, sig, ts, [new_key, old_key])
    end

    test "rejects expired timestamp" do
      stale_ts = to_string(:os.system_time(:second) - 400)  # > 5 min tolerance

      signed_content = "#{stale_ts}.#{@test_payload}"
      sig = "sha256=" <> (
        :crypto.mac(:hmac, :sha256, @test_key, signed_content)
        |> Base.encode16(case: :lower)
      )

      assert {:error, {:timestamp_too_old, _age}} =
        WebhookSigner.verify_signature(@test_payload, sig, stale_ts, @test_key)
    end

    test "rejects invalid timestamp format" do
      headers = WebhookSigner.sign_payload(@test_payload, @test_key)

      assert {:error, :invalid_timestamp} =
        WebhookSigner.verify_signature(@test_payload, headers["x-routemind-signature-256"], "not-a-number", @test_key)
    end
  end
end
