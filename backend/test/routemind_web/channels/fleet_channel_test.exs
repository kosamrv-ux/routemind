defmodule RoutemindWeb.FleetChannelTest do
  use RoutemindWeb.ChannelCase, async: true

  import Routemind.Factory

  alias RoutemindWeb.UserSocket

  setup do
    fleet = insert(:fleet)
    user = insert(:user, fleet: fleet, role: "dispatcher")

    {:ok, token, _claims} =
      Routemind.Auth.Guardian.encode_and_sign(user, %{
        "fleet_id" => fleet.id,
        "role" => user.role
      })

    {:ok, socket} = connect(UserSocket, %{"token" => token})

    %{socket: socket, fleet: fleet, user: user}
  end

  describe "join fleet:<fleet_id>" do
    test "joins own fleet channel and receives fleet_snapshot", %{socket: socket, fleet: fleet} do
      {:ok, reply, _socket} = subscribe_and_join(socket, "fleet:#{fleet.id}", %{})

      assert reply.status == "ok"
      assert Map.has_key?(reply, :vehicles)
      assert Map.has_key?(reply, :online_dispatchers)
    end

    test "cannot join a different fleet's channel", %{socket: socket} do
      other_fleet = insert(:fleet)
      {:error, reason} = subscribe_and_join(socket, "fleet:#{other_fleet.id}", %{})
      assert reason.reason == "unauthorized"
    end
  end

  describe "push request_snapshot" do
    test "server responds with fleet_snapshot", %{socket: socket, fleet: fleet} do
      {:ok, _, channel_socket} = subscribe_and_join(socket, "fleet:#{fleet.id}", %{})

      ref = push(channel_socket, "request_snapshot", %{})

      assert_reply ref, :ok, %{vehicles: _, online_dispatchers: _}
    end
  end

  describe "vehicle_moved broadcast" do
    test "vehicle_moved event is relayed to channel members", %{socket: socket, fleet: fleet} do
      {:ok, _, _channel_socket} = subscribe_and_join(socket, "fleet:#{fleet.id}", %{})

      vehicle = insert(:vehicle, fleet: fleet)

      Routemind.PubSub
      |> Phoenix.PubSub.broadcast(
        "fleet:#{fleet.id}",
        {:vehicle_moved,
         %{
           vehicle_id: vehicle.id,
           lat: 40.7128,
           lng: -74.006,
           heading: 180.0,
           speed_kmh: 45.0,
           timestamp: DateTime.utc_now()
         }}
      )

      assert_push "vehicle_moved", %{vehicle_id: _, lat: _, lng: _}
    end
  end
end
