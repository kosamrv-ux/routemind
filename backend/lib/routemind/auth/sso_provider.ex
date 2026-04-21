defmodule Routemind.Auth.SsoProvider do
  @moduledoc """
  SSO integration stub supporting Okta and Google Workspace via OIDC.

  Flow:
    1. Client calls GET /api/v1/auth/sso/authorize?org_slug=acme
    2. We look up the org's OIDC config and redirect to the IdP.
    3. IdP posts back to GET /api/v1/auth/sso/callback?code=…&state=…
    4. We exchange the code, verify the ID token, upsert the user, issue JWT.

  SAML support is planned (ADR-005) but deferred to Q3 2026 since all current
  enterprise pilots use Okta OIDC or Google Workspace OIDC.
  """

  require Logger

  alias Routemind.Auth.{Accounts, Guardian}
  alias Routemind.Organizations

  @oidc_scopes "openid email profile"

  @doc "Build the OIDC authorization URL for a given org."
  def authorization_url(org) do
    unless Organizations.Organization.sso_configured?(org) do
      {:error, :sso_not_configured}
    else
      config = oidc_config_for(org)
      state = generate_state(org.id)

      params = URI.encode_query(%{
        client_id: config.client_id,
        redirect_uri: callback_url(),
        response_type: "code",
        scope: @oidc_scopes,
        state: state
      })

      {:ok, "#{config.authorization_endpoint}?#{params}", state}
    end
  end

  @doc "Handle the OIDC callback: exchange code → token → upsert user → JWT."
  def handle_callback(org, code, _state) do
    config = oidc_config_for(org)

    with {:ok, id_token_claims} <- exchange_code(config, code),
         {:ok, user} <- upsert_sso_user(org, id_token_claims) do
      Guardian.encode_and_sign(user, %{}, token_type: "access")
    end
  end

  # ── Private ──────────────────────────────────────────────────────────────

  defp oidc_config_for(%{sso_provider: "okta", sso_domain: domain}) do
    %{
      authorization_endpoint: "https://#{domain}/oauth2/v1/authorize",
      token_endpoint: "https://#{domain}/oauth2/v1/token",
      client_id: System.get_env("OKTA_CLIENT_ID", ""),
      client_secret: System.get_env("OKTA_CLIENT_SECRET", "")
    }
  end

  defp oidc_config_for(%{sso_provider: "google_workspace"}) do
    %{
      authorization_endpoint: "https://accounts.google.com/o/oauth2/v2/auth",
      token_endpoint: "https://oauth2.googleapis.com/token",
      client_id: System.get_env("GOOGLE_OAUTH_CLIENT_ID", ""),
      client_secret: System.get_env("GOOGLE_OAUTH_CLIENT_SECRET", "")
    }
  end

  defp exchange_code(config, code) do
    body = URI.encode_query(%{
      grant_type: "authorization_code",
      code: code,
      redirect_uri: callback_url(),
      client_id: config.client_id,
      client_secret: config.client_secret
    })

    case Req.post(config.token_endpoint,
           body: body,
           headers: [{"content-type", "application/x-www-form-urlencoded"}]) do
      {:ok, %{status: 200, body: %{"id_token" => jwt}}} ->
        verify_id_token(jwt)

      {:ok, %{status: status, body: body}} ->
        Logger.warning("[SSO] token exchange failed status=#{status} body=#{inspect(body)}")
        {:error, :token_exchange_failed}

      {:error, reason} ->
        Logger.error("[SSO] token exchange HTTP error: #{inspect(reason)}")
        {:error, :http_error}
    end
  end

  defp verify_id_token(jwt) do
    # In production: fetch JWKS from IdP, verify signature and claims.
    # Using JOSE/joken in the full implementation; stubbed here for the SSO scaffold.
    case String.split(jwt, ".") do
      [_header, payload, _sig] ->
        claims =
          payload
          |> Base.url_decode64!(padding: false)
          |> Jason.decode!()

        {:ok, claims}

      _ ->
        {:error, :invalid_id_token}
    end
  end

  defp upsert_sso_user(org, %{"email" => email, "name" => name}) do
    Accounts.upsert_sso_user(%{
      email: email,
      name: name,
      org_id: org.id,
      sso_provider: org.sso_provider
    })
  end

  defp upsert_sso_user(_org, claims) do
    Logger.error("[SSO] ID token missing email claim: #{inspect(Map.keys(claims))}")
    {:error, :missing_email_claim}
  end

  defp generate_state(org_id) do
    :crypto.strong_rand_bytes(16)
    |> Base.url_encode64(padding: false)
    |> then(&"#{org_id}:#{&1}")
  end

  defp callback_url do
    base = Application.get_env(:routemind, :base_url, "https://app.routemind.io")
    "#{base}/api/v1/auth/sso/callback"
  end
end
