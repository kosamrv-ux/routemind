defmodule RoutemindWeb.Plugs.RequireRole do
  @moduledoc """
  Plug that enforces role-based access control on authenticated routes.

  Usage in router:

      pipe_through [:api, :authenticated, {RequireRole, [:fleet_admin, :super_admin]}]

  If the current user's role is not in the allowed list, the plug halts and
  returns 403 Forbidden.
  """

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  def init(allowed_roles) when is_list(allowed_roles), do: allowed_roles

  def call(conn, allowed_roles) do
    user = conn.assigns[:current_user]

    if user && user.role in allowed_roles do
      conn
    else
      conn
      |> put_status(:forbidden)
      |> json(%{
        errors: [
          %{
            code: "FORBIDDEN",
            message: "You do not have permission to perform this action",
            required_roles: Enum.map(allowed_roles, &to_string/1)
          }
        ]
      })
      |> halt()
    end
  end
end
