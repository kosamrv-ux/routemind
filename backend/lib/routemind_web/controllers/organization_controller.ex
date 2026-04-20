defmodule RoutemindWeb.OrganizationController do
  use RoutemindWeb, :controller

  alias Routemind.Organizations
  alias RoutemindWeb.Plugs.RequireRole

  action_fallback RoutemindWeb.FallbackController

  @doc "GET /api/v1/organization — current user's org details"
  def show(conn, _params) do
    org = conn.assigns.current_org
    member_count = Organizations.member_count(org)

    json(conn, %{
      data: %{
        id: org.id,
        name: org.name,
        slug: org.slug,
        plan: org.plan,
        sso_enabled: org.sso_enabled,
        sso_provider: org.sso_provider,
        max_vehicles: org.max_vehicles,
        max_drivers: org.max_drivers,
        member_count: member_count,
        settings: org.settings
      }
    })
  end

  @doc "PATCH /api/v1/organization — update org settings (admin only)"
  def update(conn, %{"organization" => params}) do
    org = conn.assigns.current_org

    with :ok <- RequireRole.check(conn, :admin),
         {:ok, updated} <- Organizations.update_organization(org, params) do
      json(conn, %{data: %{id: updated.id, name: updated.name, slug: updated.slug,
                            plan: updated.plan, settings: updated.settings}})
    end
  end
end
