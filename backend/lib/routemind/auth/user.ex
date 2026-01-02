defmodule Routemind.Auth.User do
  @moduledoc """
  User schema for dispatcher and admin accounts.

  Roles:
    - :super_admin  — cross-fleet platform administrator
    - :fleet_admin  — manages a single fleet (vehicles, drivers, routes)
    - :dispatcher   — creates and dispatches routes; cannot modify fleet config
    - :driver       — mobile-app read-only; linked to a Driver record
  """

  use Ecto.Schema
  import Ecto.Changeset

  @derive {Jason.Encoder,
           only: [:id, :fleet_id, :email, :first_name, :last_name, :role, :inserted_at]}

  @roles ~w(super_admin fleet_admin dispatcher driver)a

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "users" do
    field :email, :string
    field :password_hash, :string
    field :password, :string, virtual: true
    field :first_name, :string
    field :last_name, :string
    field :role, Ecto.Enum, values: @roles, default: :dispatcher
    field :active, :boolean, default: true
    field :last_sign_in_at, :utc_datetime

    belongs_to :fleet, Routemind.Fleet.Fleet
    # Optional — only set when role == :driver
    belongs_to :driver, Routemind.Driver, foreign_key: :driver_id

    timestamps()
  end

  @doc "Changeset for creating a new user account."
  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :password, :first_name, :last_name, :role, :fleet_id, :driver_id])
    |> validate_required([:email, :password, :first_name, :last_name, :role])
    |> validate_inclusion(:role, @roles)
    |> validate_format(:email, ~r/^[^\s]+@[^\s]+\.[^\s]+$/,
      message: "must be a valid email address"
    )
    |> validate_length(:password, min: 10, message: "must be at least 10 characters")
    |> validate_length(:first_name, min: 1, max: 80)
    |> validate_length(:last_name, min: 1, max: 80)
    |> unique_constraint(:email)
    |> hash_password()
  end

  @doc "Changeset for updating profile fields (no password change)."
  def update_changeset(user, attrs) do
    user
    |> cast(attrs, [:first_name, :last_name, :role, :active])
    |> validate_required([:first_name, :last_name])
    |> validate_inclusion(:role, @roles)
  end

  @doc "Changeset for changing password."
  def password_changeset(user, attrs) do
    user
    |> cast(attrs, [:password])
    |> validate_required([:password])
    |> validate_length(:password, min: 10)
    |> hash_password()
  end

  defp hash_password(%Ecto.Changeset{valid?: true, changes: %{password: pw}} = cs) do
    put_change(cs, :password_hash, Bcrypt.hash_pwd_salt(pw))
  end

  defp hash_password(cs), do: cs

  @doc "Returns true when the supplied plain-text password matches the stored hash."
  def verify_password(%__MODULE__{password_hash: hash}, password) do
    Bcrypt.verify_pass(password, hash)
  end

  def roles, do: @roles
end
