defmodule RoutemindWeb.ChannelCase do
  @moduledoc """
  Test case template for Phoenix channels.

  Sets up channel subscription helpers and a sandboxed Ecto connection.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      use Phoenix.ChannelTest

      @endpoint RoutemindWeb.Endpoint

      import Routemind.Factory
    end
  end

  setup tags do
    Routemind.DataCase.setup_sandbox(tags)
    :ok
  end
end
