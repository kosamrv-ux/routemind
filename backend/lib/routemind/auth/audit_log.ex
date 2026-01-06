defmodule Routemind.Auth.AuditLog do
  @moduledoc """
  Records security-relevant authentication and authorization events to the
  audit_logs table for compliance and anomaly detection.

  Events captured:
    - user.login.success
    - user.login.failure
    - user.logout
    - user.registered
    - user.password_changed
    - user.deactivated
    - token.refreshed
    - token.revoked
  """

  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Routemind.Repo

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "audit_logs" do
    field :event, :string, null: false
    field :actor_id, :binary_id
    field :actor_email, :string
    field :target_id, :binary_id
    field :fleet_id, :binary_id
    field :ip_address, :string
    field :user_agent, :string
    field :metadata, :map, default: %{}
    field :inserted_at, :utc_datetime, primary_key: false
  end

  @doc "Insert an audit log entry. Failures are logged but do not raise."
  def record(event, opts \\ []) do
    attrs = %{
      event: event,
      actor_id: opts[:actor_id],
      actor_email: opts[:actor_email],
      target_id: opts[:target_id],
      fleet_id: opts[:fleet_id],
      ip_address: opts[:ip_address],
      user_agent: opts[:user_agent],
      metadata: opts[:metadata] || %{},
      inserted_at: DateTime.utc_now() |> DateTime.truncate(:second)
    }

    %__MODULE__{}
    |> cast(attrs, [
      :event,
      :actor_id,
      :actor_email,
      :target_id,
      :fleet_id,
      :ip_address,
      :user_agent,
      :metadata,
      :inserted_at
    ])
    |> validate_required([:event])
    |> Repo.insert()
    |> case do
      {:ok, entry} -> {:ok, entry}
      {:error, cs} ->
        require Logger
        Logger.error("[AuditLog] failed to record event=#{event}: #{inspect(cs.errors)}")
        {:error, cs}
    end
  end

  @doc "Convenience: extract IP and UA from a Plug.Conn."
  def conn_metadata(conn) do
    ip =
      conn.remote_ip
      |> Tuple.to_list()
      |> Enum.join(".")

    ua = get_req_header_single(conn, "user-agent")
    {ip, ua}
  end

  @doc "Query audit log for a specific actor."
  def for_actor(actor_id, limit \\ 100) do
    Repo.all(
      from a in __MODULE__,
        where: a.actor_id == ^actor_id,
        order_by: [desc: a.inserted_at],
        limit: ^limit
    )
  end

  @doc "Query audit log for a fleet (security overview)."
  def for_fleet(fleet_id, since \\ nil, limit \\ 500) do
    base = from a in __MODULE__, where: a.fleet_id == ^fleet_id, order_by: [desc: a.inserted_at], limit: ^limit

    if since do
      Repo.all(from a in base, where: a.inserted_at >= ^since)
    else
      Repo.all(base)
    end
  end

  defp get_req_header_single(conn, header) do
    case Plug.Conn.get_req_header(conn, header) do
      [value | _] -> value
      [] -> nil
    end
  end
end
