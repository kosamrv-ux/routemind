defmodule RoutemindWeb.Router do
  use RoutemindWeb, :router

  alias RoutemindWeb.Plugs.AuthPipeline
  alias RoutemindWeb.Plugs.DeviceAuthPipeline
  alias RoutemindWeb.Plugs.FleetScope

  # ── Public pipelines ─────────────────────────────────────────────────────

  pipeline :api do
    plug :accepts, ["json"]
    plug :fetch_session
  end

  pipeline :authenticated do
    plug AuthPipeline
    plug FleetScope
  end

  pipeline :device_auth do
    plug DeviceAuthPipeline
  end

  # ── API routes ───────────────────────────────────────────────────────────

  scope "/api/v1", RoutemindWeb do
    pipe_through :api

    # Public — no auth required
    scope "/auth" do
      post "/login", AuthController, :login
      post "/refresh", AuthController, :refresh
    end

    # Health check — used by load balancer and Docker healthcheck
    get "/health", HealthController, :check

    # GPS device ingest — uses device token, not user JWT
    pipe_through :device_auth
    post "/gps/events", GpsController, :ingest
  end

  scope "/api/v1", RoutemindWeb do
    pipe_through [:api, :authenticated]

    # Auth
    delete "/auth/logout", AuthController, :logout
    get "/auth/me", AuthController, :me

    # Fleets
    resources "/fleets", FleetController, except: [:new, :edit, :delete] do
      get "/stats", FleetController, :stats, as: :stats
    end

    # Vehicles
    resources "/vehicles", VehicleController, except: [:new, :edit] do
      get "/location", VehicleController, :location, as: :location
      get "/track", VehicleController, :track, as: :track
    end

    get "/vehicles/nearby", VehicleController, :nearby

    # Drivers
    resources "/drivers", DriverController, except: [:new, :edit] do
      get "/shifts", DriverController, :shifts, as: :shifts
      get "/performance", DriverController, :performance, as: :performance
      post "/shifts/start", DriverController, :start_shift, as: :start_shift
      post "/shifts/end", DriverController, :end_shift, as: :end_shift
    end

    # Stops
    resources "/stops", StopController, except: [:new, :edit]
    get "/stops/search", StopController, :search

    # Routes
    resources "/routes", RouteController, except: [:new, :edit] do
      get "/segments", RouteController, :segments, as: :segments
      get "/track", RouteController, :track, as: :track
      post "/dispatch", RouteController, :dispatch, as: :dispatch
      post "/complete", RouteController, :complete, as: :complete
    end

    post "/routes/optimize", RouteController, :optimize

    # Analytics (stubbed for MVP)
    scope "/analytics" do
      get "/fleet-summary", AnalyticsController, :fleet_summary
      get "/driver-rankings", AnalyticsController, :driver_rankings
      get "/heatmap", AnalyticsController, :heatmap
    end
  end

  # ── WebSocket ────────────────────────────────────────────────────────────

  # This is configured in endpoint.ex:
  # socket "/socket", RoutemindWeb.UserSocket, ...

  # ── Dev tools (dev only) ─────────────────────────────────────────────────

  if Mix.env() in [:dev] do
    import Phoenix.LiveDashboard.Router

    scope "/" do
      pipe_through [:fetch_session, :protect_from_forgery]
      live_dashboard "/dashboard", metrics: RoutemindWeb.Telemetry
    end
  end
end
