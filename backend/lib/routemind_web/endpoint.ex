defmodule RoutemindWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :routemind

  # Session options
  @session_options [
    store: :cookie,
    key: "_routemind_key",
    signing_salt: "Rn8pQzYf",
    same_site: "Lax"
  ]

  socket "/socket", RoutemindWeb.UserSocket,
    websocket: [timeout: 45_000],
    longpoll: false

  # Static assets (admin panel, if any)
  plug Plug.Static,
    at: "/",
    from: :routemind,
    gzip: false,
    only: RoutemindWeb.static_paths()

  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :routemind
  end

  plug Phoenix.LiveDashboard.RequestLogger,
    param_key: "request_logger",
    cookie_key: "request_logger"

  plug Plug.RequestId
  plug RoutemindWeb.Plugs.SecurityHeaders
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head

  plug Plug.Session, @session_options
  plug RoutemindWeb.Router
end

defmodule RoutemindWeb.UserSocket do
  use Phoenix.Socket

  channel "fleet:*", RoutemindWeb.FleetChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) do
    case Routemind.Auth.Guardian.decode_and_verify(token) do
      {:ok, claims} ->
        {:ok,
         socket
         |> assign(:fleet_id, claims["fleet_id"])
         |> assign(:user_id, claims["sub"])
         |> assign(:user_role, claims["role"])}

      {:error, _} ->
        :error
    end
  end

  def connect(_, _, _), do: :error

  @impl true
  def id(socket), do: "user_socket:#{socket.assigns.user_id}"
end

defmodule RoutemindWeb do
  @moduledoc """
  Entry point for defining the web interface (controllers, views, etc).
  """

  def static_paths, do: ~w(assets fonts images favicon.ico robots.txt)

  def router do
    quote do
      use Phoenix.Router, helpers: false
      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router
    end
  end

  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  def controller do
    quote do
      use Phoenix.Controller,
        formats: [:json],
        layouts: [json: false]

      import Plug.Conn
      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: RoutemindWeb.Endpoint,
        router: RoutemindWeb.Router,
        statics: RoutemindWeb.static_paths()
    end
  end

  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
