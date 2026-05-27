defmodule RoutemindWeb.ApiKeyController do
  use RoutemindWeb, :controller

  alias Routemind.Organizations.ApiKeys

  action_fallback RoutemindWeb.FallbackController

  def index(conn, _params) do
    org_id = conn.assigns.current_org.id
    keys = ApiKeys.list(org_id)

    json(conn, %{data: Enum.map(keys, &format_key/1)})
  end

  def create(conn, %{"api_key" => params}) do
    org_id = conn.assigns.current_org.id
    user_id = conn.assigns.current_user.id

    case ApiKeys.create(org_id, user_id, params) do
      {:ok, key} ->
        # plaintext_key is included only on create
        conn
        |> put_status(:created)
        |> json(%{data: format_key_with_plaintext(key)})

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def delete(conn, %{"id" => id}) do
    org_id = conn.assigns.current_org.id

    with {:ok, _} <- ApiKeys.revoke(org_id, id, "revoked via API") do
      send_resp(conn, :no_content, "")
    end
  end

  def rotate(conn, %{"id" => id}) do
    org_id = conn.assigns.current_org.id
    user_id = conn.assigns.current_user.id

    with {:ok, new_key} <- ApiKeys.rotate(org_id, id, user_id) do
      json(conn, %{data: format_key_with_plaintext(new_key)})
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp format_key(key) do
    %{
      id: key.id,
      name: key.name,
      key_prefix: key.key_prefix,
      scopes: key.scopes,
      active: key.active,
      expires_at: dt(key.expires_at),
      last_used_at: dt(key.last_used_at),
      inserted_at: dt(key.inserted_at)
    }
  end

  defp format_key_with_plaintext(key) do
    key |> format_key() |> Map.put(:plaintext_key, key.plaintext_key)
  end

  defp dt(nil), do: nil
  defp dt(%DateTime{} = dt), do: DateTime.to_iso8601(dt)
end
