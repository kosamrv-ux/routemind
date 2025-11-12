defmodule Routemind.Drivers.Driver do
  @moduledoc """
  Ecto schema for the `drivers` table.

  A Driver is an operational entity representing a person who operates a
  vehicle. They may or may not have a linked User account (for app access).
  The `performance_score` is a composite metric updated nightly from
  shift_logs: on-time rate, idle time, fuel efficiency, and customer ratings.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  @timestamps_opts [type: :utc_datetime_usec]

  @valid_statuses ~w(available on_shift off_shift suspended)
  @valid_license_classes ~w(A B C CDL-A CDL-B CDL-C D HGV LGV)

  schema "drivers" do
    field :employee_id, :string
    field :first_name, :string
    field :last_name, :string
    field :phone, :string
    field :license_number, :string
    field :license_class, :string
    field :license_expiry, :date
    field :max_shift_hours, :decimal, default: Decimal.new("10.0")
    field :status, :string, default: "available"
    field :performance_score, :decimal
    field :total_routes_completed, :integer, default: 0

    belongs_to :fleet, Routemind.Fleets.Fleet
    belongs_to :user, Routemind.Auth.User

    has_many :shift_logs, Routemind.Drivers.ShiftLog
    has_many :route_segments, Routemind.Routes.RouteSegment

    timestamps()
  end

  def create_changeset(driver, attrs) do
    driver
    |> cast(attrs, ~w(fleet_id user_id employee_id first_name last_name phone
                      license_number license_class license_expiry max_shift_hours)a)
    |> validate_required(~w(fleet_id first_name last_name phone)a)
    |> validate_length(:first_name, min: 1, max: 100)
    |> validate_length(:last_name, min: 1, max: 100)
    |> validate_phone_format()
    |> validate_inclusion(:license_class, @valid_license_classes)
    |> validate_license_expiry()
    |> validate_number(:max_shift_hours, greater_than: 0, less_than_or_equal_to: 14)
    |> foreign_key_constraint(:fleet_id)
    |> foreign_key_constraint(:user_id)
  end

  def update_changeset(driver, attrs) do
    driver
    |> cast(attrs, ~w(employee_id first_name last_name phone license_number
                      license_class license_expiry max_shift_hours status)a)
    |> validate_length(:first_name, min: 1, max: 100)
    |> validate_length(:last_name, min: 1, max: 100)
    |> validate_inclusion(:license_class, @valid_license_classes)
    |> validate_inclusion(:status, @valid_statuses)
    |> validate_license_expiry()
  end

  @doc "Virtual field for display purposes"
  def full_name(%__MODULE__{first_name: first, last_name: last}), do: "#{first} #{last}"

  defp validate_phone_format(changeset) do
    case get_change(changeset, :phone) do
      nil -> changeset
      phone ->
        # Normalize to digits only for storage validation; display formatting in serializer
        normalized = Regex.replace(~r/[\s\-\(\)\+]/, phone, "")
        if Regex.match?(~r/\A\d{7,15}\z/, normalized) do
          changeset
        else
          add_error(changeset, :phone, "must be a valid phone number (7-15 digits)")
        end
    end
  end

  defp validate_license_expiry(changeset) do
    case get_change(changeset, :license_expiry) do
      nil -> changeset
      expiry ->
        if Date.compare(expiry, Date.utc_today()) == :gt do
          changeset
        else
          add_error(changeset, :license_expiry, "must be a future date")
        end
    end
  end
end
