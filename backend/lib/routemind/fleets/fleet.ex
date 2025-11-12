defmodule Routemind.Fleets.Fleet do
  @moduledoc """
  Ecto schema for the `fleets` table.

  A Fleet is the top-level organizational unit — typically a company or
  regional dispatch center. All vehicles, drivers, routes, and stops are
  scoped to a fleet.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  @valid_statuses ~w(active suspended cancelled)
  @required_fields ~w(name slug timezone country_code)a
  @optional_fields ~w(depot_location depot_address settings status)a

  schema "fleets" do
    field :name, :string
    field :slug, :string
    field :timezone, :string, default: "UTC"
    field :country_code, :string
    field :depot_location, Geo.PostGIS.Geometry
    field :depot_address, :string
    field :settings, :map, default: %{}
    field :status, :string, default: "active"

    has_many :vehicles, Routemind.Vehicles.Vehicle
    has_many :drivers, Routemind.Drivers.Driver
    has_many :routes, Routemind.Routes.Route
    has_many :stops, Routemind.Stops.Stop
    has_many :users, Routemind.Auth.User

    timestamps()
  end

  @doc """
  Changeset for creating a new fleet.
  Validates slug format, country code, and required fields.
  """
  def create_changeset(fleet, attrs) do
    fleet
    |> cast(attrs, @required_fields ++ @optional_fields)
    |> validate_required(@required_fields)
    |> validate_length(:name, min: 2, max: 255)
    |> validate_format(:slug, ~r/\A[a-z0-9-]+\z/, message: "must be lowercase alphanumeric with hyphens only")
    |> validate_length(:slug, min: 2, max: 100)
    |> validate_length(:country_code, is: 2)
    |> validate_inclusion(:status, @valid_statuses)
    |> validate_timezone()
    |> unique_constraint(:slug)
  end

  @doc """
  Changeset for updating fleet settings and non-slug fields.
  Slug cannot be changed after creation (would break external integrations).
  """
  def update_changeset(fleet, attrs) do
    fleet
    |> cast(attrs, ~w(name timezone depot_location depot_address settings status)a)
    |> validate_length(:name, min: 2, max: 255)
    |> validate_inclusion(:status, @valid_statuses)
    |> validate_timezone()
  end

  defp validate_timezone(changeset) do
    case get_change(changeset, :timezone) do
      nil ->
        changeset

      tz ->
        if valid_timezone?(tz) do
          changeset
        else
          add_error(changeset, :timezone, "is not a valid IANA timezone identifier")
        end
    end
  end

  # Basic validation — in production this would check against the tzdata database
  defp valid_timezone?(tz) when is_binary(tz) do
    String.contains?(tz, "/") or tz in ~w(UTC GMT)
  end

  defp valid_timezone?(_), do: false
end
