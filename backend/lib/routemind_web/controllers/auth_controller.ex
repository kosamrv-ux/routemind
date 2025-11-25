defmodule RoutemindWeb.AuthController do
  @moduledoc "Handles JWT authentication endpoints."

  use RoutemindWeb, :controller

  alias Routemind.Auth.Guardian

  action_fallback RoutemindWeb.FallbackController

  @doc "POST /api/v1/auth/login"
  def login(conn, %{"email" => email, "password" => password}) do
    case Guardian.authenticate(email, password) do
      {:ok, user, access_token, _claims} ->
        # Also issue a refresh token
        {:ok, refresh_token, _} = Guardian.encode_and_sign(user, %{}, token_type: "refresh")

        # Record last sign in
        Routemind.Repo.update_all(
          Ecto.Query.from(u in Routemind.Auth.User, where: u.id == ^user.id),
          set: [last_sign_in_at: DateTime.utc_now()]
        )

        conn
        |> put_status(:ok)
        |> json(%{
          data: %{
            tokens: %{
              access_token: access_token,
              refresh_token: refresh_token,
              expires_in: 3600
            },
            user: %{
              id: user.id,
              fleet_id: user.fleet_id,
              email: user.email,
              first_name: user.first_name,
              last_name: user.last_name,
              role: user.role
            }
          }
        })

      {:error, :invalid_credentials} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{errors: [%{code: "UNAUTHORIZED", message: "Invalid email or password"}]})
    end
  end

  @doc "POST /api/v1/auth/refresh"
  def refresh(conn, %{"refresh_token" => refresh_token}) do
    case Guardian.decode_and_verify(refresh_token, %{"typ" => "refresh"}) do
      {:ok, claims} ->
        case Guardian.resource_from_claims(claims) do
          {:ok, user} ->
            {:ok, access_token, _} = Guardian.encode_and_sign(user, %{}, token_type: "access")
            {:ok, new_refresh, _} = Guardian.encode_and_sign(user, %{}, token_type: "refresh")

            json(conn, %{
              data: %{
                access_token: access_token,
                refresh_token: new_refresh,
                expires_in: 3600
              }
            })

          {:error, _} ->
            conn
            |> put_status(:unauthorized)
            |> json(%{errors: [%{code: "UNAUTHORIZED", message: "Invalid refresh token"}]})
        end

      {:error, _} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{errors: [%{code: "UNAUTHORIZED", message: "Refresh token expired or invalid"}]})
    end
  end

  @doc "DELETE /api/v1/auth/logout"
  def logout(conn, _params) do
    # Guardian DB integration would revoke the token here
    # For MVP, client-side token deletion is sufficient
    send_resp(conn, :no_content, "")
  end

  @doc "GET /api/v1/auth/me"
  def me(conn, _params) do
    user = conn.assigns.current_user

    json(conn, %{
      data: %{
        id: user.id,
        fleet_id: user.fleet_id,
        email: user.email,
        first_name: user.first_name,
        last_name: user.last_name,
        role: user.role
      }
    })
  end
end
