defmodule Routemind.Auth.Accounts do
  @moduledoc """
  Context for user account management: registration, lookup, and password verification.
  """

  import Ecto.Query
  alias Routemind.Repo
  alias Routemind.Auth.User

  @doc "Register a new user account within a fleet."
  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Fetch a user by their primary key (binary UUID)."
  def get_user!(id), do: Repo.get!(User, id)

  @doc "Fetch a user by their primary key, returns nil if not found."
  def get_user(id), do: Repo.get(User, id)

  @doc "Find an active user by email for authentication purposes."
  def get_user_by_email(email) when is_binary(email) do
    Repo.one(from u in User, where: u.email == ^String.downcase(email) and u.active == true)
  end

  @doc "Authenticate a user by email and password. Returns {:ok, user} or {:error, reason}."
  def authenticate(email, password) do
    user = get_user_by_email(email)

    cond do
      is_nil(user) ->
        # Run the hasher anyway to prevent timing attacks
        Bcrypt.no_user_verify()
        {:error, :invalid_credentials}

      User.verify_password(user, password) ->
        {:ok, user}

      true ->
        {:error, :invalid_credentials}
    end
  end

  @doc "List all users belonging to a fleet."
  def list_fleet_users(fleet_id) do
    Repo.all(from u in User, where: u.fleet_id == ^fleet_id, order_by: [asc: u.last_name])
  end

  @doc "Update a user's profile fields."
  def update_user(%User{} = user, attrs) do
    user
    |> User.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Deactivate a user account (soft delete)."
  def deactivate_user(%User{} = user) do
    user
    |> Ecto.Changeset.change(active: false)
    |> Repo.update()
  end

  @doc "Change a user's password."
  def change_password(%User{} = user, new_password) do
    user
    |> User.password_changeset(%{password: new_password})
    |> Repo.update()
  end

  @doc "Record the timestamp of a successful sign-in."
  def touch_last_sign_in(%User{id: id}) do
    Repo.update_all(
      from(u in User, where: u.id == ^id),
      set: [last_sign_in_at: DateTime.utc_now()]
    )
  end
end
