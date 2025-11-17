defmodule RoutemindWeb.ConnCase do
  @moduledoc """
  This module defines the test case to be used by tests that require
  setting up a connection. It imports conveniences for testing with connections.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      use RoutemindWeb, :verified_routes
      import Plug.Conn
      import Phoenix.ConnTest
      import Routemind.Factory
      import RoutemindWeb.ConnCase

      alias RoutemindWeb.Router.Helpers, as: Routes

      @endpoint RoutemindWeb.Endpoint
    end
  end

  setup tags do
    Routemind.DataCase.setup_sandbox(tags)

    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end

  @doc """
  Returns a connection authenticated as the given user.
  Creates a JWT access token via Guardian and sets the Authorization header.
  """
  def authenticated_conn(conn, user) do
    {:ok, token, _claims} = Routemind.Auth.Guardian.encode_and_sign(user, %{
      fleet_id: user.fleet_id,
      role: user.role
    })
    Plug.Conn.put_req_header(conn, "authorization", "Bearer #{token}")
  end
end
