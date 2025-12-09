defmodule RoutemindWeb.AuthJSON do
  @moduledoc "JSON serialization for authentication endpoints."

  alias Routemind.Auth.User

  def login(%{user: user, access_token: at, refresh_token: rt, fleet: fleet}) do
    %{
      data: %{
        access_token: at,
        refresh_token: rt,
        token_type: "Bearer",
        expires_in: 3600,
        user: user_data(user),
        fleet: %{id: fleet.id, name: fleet.name, slug: fleet.slug, timezone: fleet.timezone}
      }
    }
  end

  def refresh(%{access_token: at, expires_in: exp}) do
    %{data: %{access_token: at, token_type: "Bearer", expires_in: exp}}
  end

  def me(%{user: user}) do
    %{data: user_data(user)}
  end

  defp user_data(%User{} = u) do
    %{
      id: u.id,
      email: u.email,
      first_name: u.first_name,
      last_name: u.last_name,
      role: u.role,
      fleet_id: u.fleet_id
    }
  end
end
