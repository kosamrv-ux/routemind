defmodule Routemind.Organizations.Organization do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_plans ~w[starter growth enterprise]
  @valid_sso_providers ~w[okta google_workspace azure_ad]

  schema "organizations" do
    field :name, :string
    field :slug, :string
    field :plan, :string, default: "starter"
    field :settings, :map, default: %{}
    field :sso_enabled, :boolean, default: false
    field :sso_provider, :string
    field :sso_domain, :string
    field :max_vehicles, :integer, default: 50
    field :max_drivers, :integer, default: 100

    has_many :users, Routemind.Auth.User
    has_many :fleets, Routemind.Fleets.Fleet
    has_many :vehicles, Routemind.Vehicles.Vehicle
    has_many :drivers, Routemind.Drivers.Driver
    has_many :routes, Routemind.Routes.Route
    has_many :api_keys, Routemind.Organizations.ApiKey

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(org, attrs) do
    org
    |> cast(attrs, [:name, :slug, :plan, :settings, :sso_enabled, :sso_provider, :sso_domain,
                    :max_vehicles, :max_drivers])
    |> validate_required([:name, :slug])
    |> validate_length(:name, min: 2, max: 120)
    |> validate_format(:slug, ~r/\A[a-z0-9\-]{2,64}\z/,
        message: "must be lowercase alphanumeric with hyphens")
    |> validate_inclusion(:plan, @valid_plans)
    |> validate_inclusion(:sso_provider, @valid_sso_providers, allow_nil: true)
    |> validate_number(:max_vehicles, greater_than: 0, less_than_or_equal_to: 10_000)
    |> validate_number(:max_drivers, greater_than: 0, less_than_or_equal_to: 50_000)
    |> unique_constraint(:slug)
  end

  def enterprise?(%__MODULE__{plan: "enterprise"}), do: true
  def enterprise?(_), do: false

  def sso_configured?(%__MODULE__{sso_enabled: true, sso_provider: p, sso_domain: d})
      when not is_nil(p) and not is_nil(d), do: true
  def sso_configured?(_), do: false
end
