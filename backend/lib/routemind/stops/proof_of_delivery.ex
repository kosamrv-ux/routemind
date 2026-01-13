defmodule Routemind.Stops.ProofOfDelivery do
  @moduledoc """
  Handles proof-of-delivery (POD) capture for stop completion.

  A POD record can include:
    - photo_url    — S3 URL to driver-uploaded photo
    - signature    — Base64-encoded SVG or PNG of customer signature
    - notes        — Free-text delivery notes
    - recipient    — Name of person who accepted the delivery
    - geo_location — GPS coordinates at time of delivery (Geo.Point)

  The POD is linked to a Stop and immutable once created. If a re-delivery
  is needed, a new Stop is created and a new POD attached.
  """

  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Routemind.Repo

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "proof_of_deliveries" do
    field :photo_url, :string
    field :signature, :string
    field :notes, :string
    field :recipient, :string
    field :geo_location, Geo.PostGIS.Geometry

    belongs_to :stop, Routemind.Stop
    belongs_to :driver, Routemind.Driver

    timestamps(updated_at: false)
  end

  def changeset(pod, attrs) do
    pod
    |> cast(attrs, [:photo_url, :signature, :notes, :recipient, :geo_location, :stop_id, :driver_id])
    |> validate_required([:stop_id, :driver_id])
    |> validate_length(:notes, max: 500)
    |> validate_length(:recipient, max: 120)
    |> unique_constraint(:stop_id, message: "stop already has a proof of delivery")
  end

  @doc "Create a new POD and mark the associated stop as :completed."
  def create_and_complete_stop(attrs) do
    Repo.transaction(fn ->
      pod = Repo.insert!(%__MODULE__{} |> changeset(attrs))

      Repo.update_all(
        from(s in Routemind.Stop, where: s.id == ^pod.stop_id),
        set: [status: :completed, completed_at: DateTime.utc_now() |> DateTime.truncate(:second)]
      )

      pod
    end)
  end

  @doc "Fetch the POD for a given stop, if any."
  def for_stop(stop_id) do
    Repo.one(from p in __MODULE__, where: p.stop_id == ^stop_id, preload: [:driver])
  end

  @doc "Generate a time-limited pre-signed S3 URL for photo upload."
  def presign_photo_upload(stop_id, driver_id, content_type \\ "image/jpeg") do
    key = "pods/#{driver_id}/#{stop_id}/#{:os.system_time(:millisecond)}.jpg"
    bucket = Application.fetch_env!(:routemind, :s3_bucket)

    # ExAws.S3.presigned_url is used in production; mock for test env
    case Application.get_env(:routemind, :env) do
      :test ->
        {:ok, "https://s3.example.com/#{bucket}/#{key}"}

      _ ->
        ExAws.S3.presigned_url(ExAws.Config.new(:s3), :put, bucket, key,
          expires_in: 300,
          headers: [{"content-type", content_type}]
        )
    end
  end
end
