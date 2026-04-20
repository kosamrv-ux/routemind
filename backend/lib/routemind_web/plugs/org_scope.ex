defmodule RoutemindWeb.Plugs.OrgScope do
  @moduledoc """
  Plug that resolves the current organization from the authenticated user
  and stores it in conn.assigns.current_org.

  Must run after AuthPipeline so conn.assigns.current_user is populated.
  Halts with 403 if the user has no org (should not happen in normal flow,
  but could occur for admin/superuser accounts).
  """

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias Routemind.Organizations

  def init(opts), do: opts

  def call(conn, _opts) do
    user = conn.assigns[:current_user]

    cond do
      is_nil(user) ->
        # AuthPipeline should have halted first; this is a safety net
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "authentication required"})
        |> halt()

      is_nil(user.org_id) ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "user is not associated with an organization"})
        |> halt()

      true ->
        case Organizations.get_organization(user.org_id) do
          {:ok, org} ->
            conn
            |> assign(:current_org, org)

          {:error, :not_found} ->
            conn
            |> put_status(:forbidden)
            |> json(%{error: "organization not found"})
            |> halt()
        end
    end
  end
end
