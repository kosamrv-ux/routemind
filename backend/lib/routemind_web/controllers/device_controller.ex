defmodule RoutemindWeb.DeviceController do
  @moduledoc """
  REST controller for GPS device token registration.

  Fleet admins register physical devices (tablets in vehicles, standalone GPS units)
  and receive a device token to embed in firmware. Tokens are stored in Redis with
  metadata linking them to a specific vehicle.

  Device token format: "rtmd_" <> 32 random hex chars
  Redis key: "device:<token>" → JSON {vehicle_id, fleet_id, registered_at, last_seen_at}
  TTL: 2 years (renewable on rotation)
  """

  use RoutemindWeb, :controller

  require Logger

  alias Routemind.Repo
  alias Routemind.Vehicles.Vehicle

  action_fallback RoutemindWeb.FallbackController

  @token_ttl_sec 2 * 365 * 24 * 60 * 60
  @token_prefix "rtmd_"

  @doc "POST /api/v1/devices — register a new device token for a vehicle"
  def create(conn, %{"device" => %{"vehicle_id" => vehicle_id}}) do
    fleet_id = conn.assigns.fleet_id

    # Only admins may register devices
    unless conn.assigns.current_user.role == "admin" do
      {:error, :forbidden}
    else
      with vehicle when not is_nil(vehicle) <-
             Repo.get_by(Vehicle, id: vehicle_id, fleet_id: fleet_id),
           {:ok, token} <- generate_token(),
           :ok <- store_device_token(token, vehicle, fleet_id) do
        conn
        |> put_status(:created)
        |> json(%{
          data: %{
            token: token,
            vehicle_id: vehicle.id,
            fleet_id: fleet_id,
            expires_in_days: div(@token_ttl_sec, 86_400),
            usage: %{
              header: "X-Device-Token",
              endpoint: "POST /api/v1/gps/events",
              note: "Embed this token in firmware. It cannot be retrieved again."
            }
          }
        })
      else
        nil -> {:error, :not_found}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc "DELETE /api/v1/devices/:token — revoke a device token"
  def delete(conn, %{"token" => token}) do
    unless conn.assigns.current_user.role == "admin" do
      {:error, :forbidden}
    else
      # Verify token belongs to this fleet before revoking
      case Redix.command(:redix, ["GET", "device:#{token}"]) do
        {:ok, nil} ->
          {:error, :not_found}

        {:ok, json} ->
          data = Jason.decode!(json)

          if data["fleet_id"] == conn.assigns.fleet_id do
            {:ok, _} = Redix.command(:redix, ["DEL", "device:#{token}"])
            Logger.info("Device token revoked", fleet_id: conn.assigns.fleet_id, token_prefix: String.slice(token, 0, 10))
            send_resp(conn, :no_content, "")
          else
            {:error, :forbidden}
          end
      end
    end
  end

  defp generate_token do
    token = @token_prefix <> (:crypto.strong_rand_bytes(16) |> Base.encode16(case: :lower))
    {:ok, token}
  end

  defp store_device_token(token, vehicle, fleet_id) do
    payload = Jason.encode!(%{
      vehicle_id: vehicle.id,
      fleet_id: fleet_id,
      vehicle_registration: vehicle.registration,
      registered_at: DateTime.utc_now() |> DateTime.to_iso8601(),
      last_seen_at: nil
    })

    case Redix.command(:redix, ["SET", "device:#{token}", payload, "EX", @token_ttl_sec]) do
      {:ok, "OK"} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end
