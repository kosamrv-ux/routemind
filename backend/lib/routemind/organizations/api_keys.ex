defmodule Routemind.Organizations.ApiKeys do
  @moduledoc "CRUD and verification for organization API keys."

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Organizations.ApiKey

  @doc "Create a new API key. Returns {:ok, api_key} where api_key.plaintext_key is set once."
  def create(org_id, created_by_id, attrs) do
    attrs = Map.merge(attrs, %{"org_id" => org_id, "created_by_id" => created_by_id})

    %ApiKey{}
    |> ApiKey.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "List active API keys for an org (hashes omitted from response layer)."
  def list(org_id) do
    ApiKey
    |> where([k], k.org_id == ^org_id and k.active == true)
    |> order_by([k], k.inserted_at)
    |> Repo.all()
  end

  @doc "Get a key by id, scoped to org."
  def get(org_id, key_id) do
    case Repo.get_by(ApiKey, id: key_id, org_id: org_id) do
      nil -> {:error, :not_found}
      key -> {:ok, key}
    end
  end

  @doc """
  Verify a plaintext API key.
  Returns {:ok, api_key} on success, {:error, reason} otherwise.
  Touches last_used_at + ip asynchronously to avoid blocking the request path.
  """
  def verify(plaintext, remote_ip \\ nil) do
    prefix = String.slice(plaintext, 0, 16)

    case Repo.get_by(ApiKey, key_prefix: prefix) do
      nil ->
        # Constant-time dummy compare to prevent timing attacks
        Bcrypt.no_user_verify()
        {:error, :invalid_key}

      key ->
        if Bcrypt.verify_pass(plaintext, key.key_hash) and ApiKey.active?(key) do
          touch_async(key, remote_ip)
          {:ok, key}
        else
          {:error, :invalid_key}
        end
    end
  end

  @doc "Revoke a key. Reason is logged in the audit trail."
  def revoke(org_id, key_id, reason \\ "revoked by admin") do
    with {:ok, key} <- get(org_id, key_id) do
      key
      |> ApiKey.revoke_changeset(reason)
      |> Repo.update()
    end
  end

  @doc "Rotate a key: revoke the old one and issue a new one with the same settings."
  def rotate(org_id, key_id, user_id) do
    with {:ok, old_key} <- get(org_id, key_id) do
      Repo.transaction(fn ->
        {:ok, _} = old_key |> ApiKey.revoke_changeset("rotated") |> Repo.update()

        {:ok, new_key} =
          create(org_id, user_id, %{
            "name" => old_key.name <> " (rotated)",
            "scopes" => old_key.scopes,
            "expires_at" => old_key.expires_at
          })

        new_key
      end)
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp touch_async(key, ip) do
    Task.Supervisor.start_child(Routemind.TaskSupervisor, fn ->
      Repo.update_all(
        from(k in ApiKey, where: k.id == ^key.id),
        set: [last_used_at: DateTime.utc_now(), last_used_ip: to_string(ip)]
      )
    end)
  end
end
