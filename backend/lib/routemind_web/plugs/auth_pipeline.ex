defmodule RoutemindWeb.Plugs.AuthPipeline do
  @moduledoc """
  Guardian authentication pipeline plug.

  Verifies the Bearer JWT in the Authorization header, loads the user,
  and puts current_user and fleet_id into conn.assigns.

  If the token is missing or invalid, returns 401 immediately.
  """

  use Guardian.Plug.Pipeline,
    otp_app: :routemind,
    module: Routemind.Auth.Guardian,
    error_handler: RoutemindWeb.Plugs.AuthErrorHandler

  plug Guardian.Plug.VerifyHeader, scheme: "Bearer"
  plug Guardian.Plug.EnsureAuthenticated
  plug Guardian.Plug.LoadResource, allow_blank: false
end

defmodule RoutemindWeb.Plugs.AuthErrorHandler do
  @moduledoc "Handles Guardian authentication errors."

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  @impl Guardian.Plug.ErrorHandler
  def auth_error(conn, {type, _reason}, _opts) do
    message =
      case type do
        :unauthenticated -> "Authentication required"
        :invalid_token -> "Invalid or expired token"
        :token_not_found -> "Token not found"
        _ -> "Authentication failed"
      end

    conn
    |> put_status(:unauthorized)
    |> json(%{errors: [%{code: "UNAUTHORIZED", message: message}]})
    |> halt()
  end
end

defmodule RoutemindWeb.Plugs.FleetScope do
  @moduledoc """
  Extracts fleet_id and current_user from the Guardian-loaded resource
  and puts them into conn.assigns for downstream use.
  """

  import Plug.Conn
  alias Routemind.Auth.Guardian

  def init(opts), do: opts

  def call(conn, _opts) do
    user = Guardian.Plug.current_resource(conn)
    claims = Guardian.Plug.current_claims(conn)

    conn
    |> assign(:current_user, user)
    |> assign(:fleet_id, Map.get(claims, "fleet_id") || user.fleet_id)
    |> assign(:user_role, user.role)
  end
end

defmodule RoutemindWeb.Plugs.DeviceAuthPipeline do
  @moduledoc """
  Authentication plug for GPS device tokens.

  Device tokens are passed via X-Device-Token header and stored in Redis
  with their associated fleet_id. This is a separate auth mechanism from
  user JWTs to allow fine-grained revocation of device access.
  """

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  def init(opts), do: opts

  def call(conn, _opts) do
    case get_req_header(conn, "x-device-token") do
      [token | _] ->
        case validate_device_token(token) do
          {:ok, fleet_id} ->
            assign(conn, :fleet_id, fleet_id)

          {:error, _} ->
            conn
            |> put_status(:unauthorized)
            |> json(%{errors: [%{code: "UNAUTHORIZED", message: "Invalid device token"}]})
            |> halt()
        end

      [] ->
        conn
        |> put_status(:unauthorized)
        |> json(%{errors: [%{code: "UNAUTHORIZED", message: "X-Device-Token header required"}]})
        |> halt()
    end
  end

  defp validate_device_token(token) do
    # In production: lookup token in Redis
    # Pattern: HGETALL "device_token:<token>" → {fleet_id: "...", status: "active"}
    case Redix.command(:redix, ["HGETALL", "device_token:#{token}"]) do
      {:ok, fields} when length(fields) > 0 ->
        data = Enum.chunk_every(fields, 2) |> Map.new(fn [k, v] -> {k, v} end)

        if data["status"] == "active" do
          {:ok, data["fleet_id"]}
        else
          {:error, :device_suspended}
        end

      _ ->
        {:error, :token_not_found}
    end
  end
end
