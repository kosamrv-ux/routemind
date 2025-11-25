defmodule Routemind.Auth.Guardian do
  @moduledoc """
  Guardian implementation for JWT-based authentication.

  Tokens include the user's fleet_id and role as custom claims so that
  downstream plugs can authorize requests without a database lookup on
  every request (fleet_id and role are stable across token lifetime).
  """

  use Guardian, otp_app: :routemind

  alias Routemind.Auth.User
  alias Routemind.Repo

  @impl Guardian
  def subject_for_token(%User{id: id}, _claims), do: {:ok, id}
  def subject_for_token(_, _), do: {:error, :invalid_resource}

  @impl Guardian
  def resource_from_claims(%{"sub" => id}) do
    case Repo.get(User, id) do
      nil -> {:error, :resource_not_found}
      user -> {:ok, user}
    end
  end

  def resource_from_claims(_), do: {:error, :invalid_claims}

  @impl Guardian
  def build_claims(claims, %User{} = user, _opts) do
    claims =
      claims
      |> Map.put("fleet_id", user.fleet_id)
      |> Map.put("role", user.role)

    {:ok, claims}
  end

  # ── Helper functions ──────────────────────────────────────────────────────────

  @doc "Authenticates a user with email/password. Returns {:ok, user, token} or {:error, reason}."
  def authenticate(email, password) do
    with {:ok, user} <- find_user(email),
         :ok <- verify_password(user, password),
         {:ok, token, claims} <- encode_and_sign(user, %{}, token_type: "access") do
      {:ok, user, token, claims}
    end
  end

  defp find_user(email) do
    case Repo.get_by(User, email: String.downcase(email), status: "active") do
      nil -> {:error, :invalid_credentials}
      user -> {:ok, user}
    end
  end

  defp verify_password(user, password) do
    if Bcrypt.verify_pass(password, user.hashed_password) do
      :ok
    else
      # Always compute hash to prevent timing attacks
      Bcrypt.no_user_verify()
      {:error, :invalid_credentials}
    end
  end
end

defmodule Routemind.Auth.User do
  @moduledoc "Ecto schema for the `users` table."

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  schema "users" do
    field :email, :string
    field :hashed_password, :string
    field :first_name, :string
    field :last_name, :string
    field :role, :string
    field :phone, :string
    field :last_sign_in_at, :utc_datetime_usec
    field :status, :string, default: "active"

    belongs_to :fleet, Routemind.Fleets.Fleet

    timestamps()
  end

  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, ~w(fleet_id email first_name last_name role phone)a)
    |> validate_required(~w(fleet_id email first_name last_name role)a)
    |> validate_format(:email, ~r/@/)
    |> unique_constraint(:email)
    |> cast_password(attrs)
  end

  defp cast_password(changeset, %{"password" => password}) when byte_size(password) >= 8 do
    put_change(changeset, :hashed_password, Bcrypt.hash_pwd_salt(password))
  end
  defp cast_password(changeset, _), do: changeset
end
