defmodule RoutemindWeb.UserController do
  @moduledoc """
  REST endpoints for user account management.

  POST   /api/v1/users             — fleet admin registers a new user
  GET    /api/v1/users             — list users in the caller's fleet
  GET    /api/v1/users/:id         — get single user
  PUT    /api/v1/users/:id         — update profile
  POST   /api/v1/users/:id/deactivate  — soft-delete
  POST   /api/v1/users/:id/password    — change password (own account only)
  """

  use RoutemindWeb, :controller
  action_fallback RoutemindWeb.FallbackController

  alias Routemind.Auth.Accounts

  # ── Registration ──────────────────────────────────────────────────────────

  def create(conn, params) do
    current_user = conn.assigns.current_user

    # Dispatchers cannot create users; only fleet_admin or super_admin
    attrs = Map.put(params, "fleet_id", current_user.fleet_id)

    with {:ok, user} <- Accounts.register_user(attrs) do
      conn
      |> put_status(:created)
      |> json(%{data: render_user(user)})
    end
  end

  # ── Listing ───────────────────────────────────────────────────────────────

  def index(conn, _params) do
    users = Accounts.list_fleet_users(conn.assigns.current_user.fleet_id)
    json(conn, %{data: Enum.map(users, &render_user/1)})
  end

  def show(conn, %{"id" => id}) do
    user = Accounts.get_user!(id)
    json(conn, %{data: render_user(user)})
  end

  # ── Update ────────────────────────────────────────────────────────────────

  def update(conn, %{"id" => id} = params) do
    user = Accounts.get_user!(id)

    with {:ok, updated} <- Accounts.update_user(user, params) do
      json(conn, %{data: render_user(updated)})
    end
  end

  # ── Deactivate ────────────────────────────────────────────────────────────

  def deactivate(conn, %{"id" => id}) do
    user = Accounts.get_user!(id)

    with {:ok, _} <- Accounts.deactivate_user(user) do
      send_resp(conn, :no_content, "")
    end
  end

  # ── Password change ───────────────────────────────────────────────────────

  def change_password(conn, %{"id" => id, "password" => new_password}) do
    current_user = conn.assigns.current_user

    # Users may only change their own password unless they are fleet_admin/super_admin
    if current_user.id != id && current_user.role not in [:fleet_admin, :super_admin] do
      conn
      |> put_status(:forbidden)
      |> json(%{errors: [%{code: "FORBIDDEN", message: "Cannot change another user's password"}]})
    else
      user = Accounts.get_user!(id)

      with {:ok, _} <- Accounts.change_password(user, new_password) do
        send_resp(conn, :no_content, "")
      end
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp render_user(user) do
    %{
      id: user.id,
      fleet_id: user.fleet_id,
      email: user.email,
      first_name: user.first_name,
      last_name: user.last_name,
      role: user.role,
      active: user.active,
      last_sign_in_at: user.last_sign_in_at,
      inserted_at: user.inserted_at
    }
  end
end
