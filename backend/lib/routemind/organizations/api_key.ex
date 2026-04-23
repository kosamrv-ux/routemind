defmodule Routemind.Organizations.ApiKey do
  @moduledoc """
  API keys for machine-to-machine access (CI/CD, third-party integrations).

  Keys are stored as a bcrypt hash; the plaintext is shown exactly once
  at creation time.  Prefix `rmk_live_` helps secret scanners identify leaks.

  Scopes follow a resource:action pattern, e.g. "routes:read", "vehicles:write".
  The empty scope list means all read permissions (conservative default).
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_scopes ~w[
    routes:read routes:write
    vehicles:read vehicles:write
    drivers:read drivers:write
    stops:read stops:write
    analytics:read
    webhooks:manage
    admin:read
  ]

  schema "api_keys" do
    field :name, :string
    field :key_prefix, :string
    field :key_hash, :string
    field :scopes, {:array, :string}, default: []
    field :active, :boolean, default: true
    field :expires_at, :utc_datetime_usec
    field :last_used_at, :utc_datetime_usec
    field :last_used_ip, :string
    field :revoked_at, :utc_datetime_usec
    field :revoke_reason, :string

    # Virtual — only populated on create/rotate, never persisted
    field :plaintext_key, :string, virtual: true

    belongs_to :organization, Routemind.Organizations.Organization
    belongs_to :created_by, Routemind.Auth.User

    timestamps(type: :utc_datetime_usec)
  end

  def create_changeset(key, attrs) do
    key
    |> cast(attrs, [:name, :scopes, :expires_at, :org_id, :created_by_id])
    |> validate_required([:name, :org_id])
    |> validate_length(:name, min: 2, max: 80)
    |> validate_subset(:scopes, @valid_scopes)
    |> generate_key()
  end

  def revoke_changeset(key, reason) do
    key
    |> change(active: false, revoked_at: DateTime.utc_now(), revoke_reason: reason)
  end

  def touch_usage(key, ip) do
    key
    |> change(last_used_at: DateTime.utc_now(), last_used_ip: ip)
  end

  def valid_scopes, do: @valid_scopes

  def expired?(%__MODULE__{expires_at: nil}), do: false
  def expired?(%__MODULE__{expires_at: exp}), do: DateTime.compare(exp, DateTime.utc_now()) == :lt

  def active?(%__MODULE__{active: false}), do: false
  def active?(%__MODULE__{revoked_at: r}) when not is_nil(r), do: false
  def active?(key), do: not expired?(key)

  # ── Private ──────────────────────────────────────────────────────────────

  defp generate_key(changeset) do
    raw = :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
    plaintext = "rmk_live_#{raw}"
    prefix = String.slice(plaintext, 0, 16)
    hash = Bcrypt.hash_pwd_salt(plaintext)

    changeset
    |> put_change(:key_prefix, prefix)
    |> put_change(:key_hash, hash)
    |> put_change(:plaintext_key, plaintext)
  end
end
