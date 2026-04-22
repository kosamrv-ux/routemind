defmodule Routemind.Webhooks.WebhookSubscription do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_events ~w[
    route.created route.dispatched route.completed route.failed
    vehicle.location_updated vehicle.offline
    driver.shift_started driver.shift_ended
    stop.arrived stop.departed stop.failed
    geofence.entered geofence.exited
  ]

  schema "webhook_subscriptions" do
    field :url, :string
    field :secret, :string
    field :events, {:array, :string}, default: []
    field :active, :boolean, default: true
    field :description, :string
    field :failure_count, :integer, default: 0
    field :last_triggered_at, :utc_datetime_usec
    field :last_error, :string

    belongs_to :organization, Routemind.Organizations.Organization

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(sub, attrs) do
    sub
    |> cast(attrs, [:url, :events, :active, :description, :org_id])
    |> validate_required([:url, :events, :org_id])
    |> validate_format(:url, ~r{\Ahttps?://}i, message: "must be a valid HTTP/HTTPS URL")
    |> validate_length(:url, max: 2048)
    |> validate_length(:events, min: 1, max: 20, message: "must subscribe to 1–20 events")
    |> validate_subset(:events, @valid_events,
        message: "contains unknown event type(s)")
    |> put_secret()
    |> unique_constraint([:org_id, :url])
  end

  def valid_events, do: @valid_events

  defp put_secret(%Ecto.Changeset{data: %{secret: nil}} = changeset) do
    # Generate a signing secret on first create; never overwrite on update
    put_change(changeset, :secret, generate_secret())
  end
  defp put_secret(changeset), do: changeset

  defp generate_secret do
    "whsec_" <> Base.hex_encode32(:crypto.strong_rand_bytes(20), case: :lower, padding: false)
  end
end
