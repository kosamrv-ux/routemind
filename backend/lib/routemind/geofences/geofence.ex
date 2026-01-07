defmodule Routemind.Geofences.Geofence do
  @moduledoc """
  A geofence is a named geographic boundary (polygon) associated with a fleet.

  When a vehicle enters or exits a geofence, the GPS processing pipeline
  fires a GpsEvent with type "geofence_enter" or "geofence_exit" and
  publishes an alert through the FleetChannel.

  Trigger modes:
    :enter  — alert on entry only
    :exit   — alert on exit only
    :both   — alert on both entry and exit
  """

  use Ecto.Schema
  import Ecto.Changeset

  @trigger_modes ~w(enter exit both)a

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "geofences" do
    field :name, :string
    field :description, :string
    field :boundary, Geo.PostGIS.Geometry
    field :trigger_mode, Ecto.Enum, values: @trigger_modes, default: :both
    field :active, :boolean, default: true
    field :metadata, :map, default: %{}

    belongs_to :fleet, Routemind.Fleet.Fleet

    timestamps()
  end

  def changeset(geofence, attrs) do
    geofence
    |> cast(attrs, [:name, :description, :boundary, :trigger_mode, :active, :fleet_id, :metadata])
    |> validate_required([:name, :boundary, :fleet_id])
    |> validate_length(:name, min: 1, max: 120)
    |> validate_inclusion(:trigger_mode, @trigger_modes)
    |> unique_constraint([:fleet_id, :name])
  end
end
