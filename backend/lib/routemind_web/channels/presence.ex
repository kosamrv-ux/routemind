defmodule RoutemindWeb.Presence do
  @moduledoc """
  Phoenix Presence for tracking connected dispatchers in fleet channels.

  Presence state is stored in-memory across all nodes via PubSub.
  When a dispatcher connects, their user_id and metadata are registered.
  When they disconnect (cleanly or via crash), presence is automatically
  removed and a diff is broadcast to remaining subscribers.
  """

  use Phoenix.Presence,
    otp_app: :routemind,
    pubsub_server: Routemind.PubSub
end
