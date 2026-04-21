defmodule RoutemindWeb.SsoController do
  use RoutemindWeb, :controller

  alias Routemind.Auth.SsoProvider
  alias Routemind.Organizations

  action_fallback RoutemindWeb.FallbackController

  @doc """
  GET /api/v1/auth/sso/authorize?org_slug=acme
  Returns a redirect URL for the identity provider.
  """
  def authorize(conn, %{"org_slug" => slug}) do
    with {:ok, org} <- Organizations.get_by_slug(slug),
         {:ok, url, _state} <- SsoProvider.authorization_url(org) do
      json(conn, %{data: %{redirect_url: url}})
    else
      {:error, :not_found} ->
        conn |> put_status(404) |> json(%{error: "organization not found"})

      {:error, :sso_not_configured} ->
        conn |> put_status(422) |> json(%{error: "SSO is not configured for this organization"})
    end
  end

  @doc """
  GET /api/v1/auth/sso/callback?code=…&state=…
  Exchanges the authorization code for a JWT and returns it.
  """
  def callback(conn, %{"code" => code, "state" => state}) do
    # State encodes org_id:nonce — parse org_id to find the right config
    org_id = state |> String.split(":") |> List.first()

    with {:ok, org} <- Organizations.get_organization(org_id),
         {:ok, jwt, _claims} <- SsoProvider.handle_callback(org, code, state) do
      json(conn, %{data: %{token: jwt, token_type: "Bearer"}})
    else
      {:error, :not_found} ->
        conn |> put_status(404) |> json(%{error: "organization not found"})

      {:error, reason} ->
        conn
        |> put_status(401)
        |> json(%{error: "SSO authentication failed", detail: to_string(reason)})
    end
  end
end
