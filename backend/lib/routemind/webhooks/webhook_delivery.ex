defmodule Routemind.Webhooks.WebhookDelivery do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "webhook_deliveries" do
    field :event_type, :string
    field :request_body, :string
    field :response_status, :integer
    field :error, :string
    field :delivered_at, :utc_datetime_usec

    belongs_to :subscription, Routemind.Webhooks.WebhookSubscription
    belongs_to :organization, Routemind.Organizations.Organization

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(delivery, attrs) do
    delivery
    |> cast(attrs, [:subscription_id, :org_id, :event_type, :request_body,
                    :response_status, :error, :delivered_at])
    |> validate_required([:subscription_id, :org_id, :event_type])
  end
end
