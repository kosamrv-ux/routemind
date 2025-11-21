#!/usr/bin/env elixir
# Development seed data for RouteMind.
#
# Creates a realistic dev fleet with vehicles, drivers, stops, and a route
# so the dashboard has something meaningful to display immediately.
#
# Safe to run multiple times — uses unique constraints to avoid duplicates.

alias Routemind.Repo
alias Routemind.Fleets.Fleet
alias Routemind.Vehicles.Vehicle
alias Routemind.Drivers.Driver
alias Routemind.Auth.User
alias Routemind.Stops.Stop
alias Routemind.Routes.Route

require Logger

Logger.info("Seeding development database...")

# ── Fleet ────────────────────────────────────────────────────────────────────

fleet =
  case Repo.get_by(Fleet, slug: "metro-express-dev") do
    nil ->
      %Fleet{}
      |> Fleet.create_changeset(%{
        name: "Metro Express Logistics (Dev)",
        slug: "metro-express-dev",
        timezone: "America/New_York",
        country_code: "US",
        depot_location: %Geo.Point{coordinates: {-74.0060, 40.7128}, srid: 4326},
        depot_address: "100 Logistics Blvd, Newark, NJ 07101",
        settings: %{
          "off_route_threshold_m" => 500,
          "eta_buffer_percent" => 10
        }
      })
      |> Repo.insert!()

    existing ->
      existing
  end

Logger.info("Fleet: #{fleet.name} (#{fleet.id})")

# ── Admin user ───────────────────────────────────────────────────────────────

_admin =
  case Repo.get_by(User, email: "admin@routemind.dev") do
    nil ->
      %User{}
      |> Ecto.Changeset.cast(%{
        fleet_id: fleet.id,
        email: "admin@routemind.dev",
        hashed_password: Bcrypt.hash_pwd_salt("Password123!"),
        first_name: "Alex",
        last_name: "Dispatcher",
        role: "fleet_admin",
        phone: "+12125550001",
        status: "active"
      }, ~w(fleet_id email hashed_password first_name last_name role phone status)a)
      |> Repo.insert!()

    existing ->
      existing
  end

# ── Vehicles ─────────────────────────────────────────────────────────────────

vehicles_data = [
  %{plate: "NJ-2301-RM", type: "van", cap: 1500, make: "Mercedes", model: "Sprinter", year: 2022,
    lat: 40.7282, lng: -74.0776},
  %{plate: "NJ-2302-RM", type: "box_truck", cap: 5000, make: "Isuzu", model: "NPR-HD", year: 2021,
    lat: 40.7489, lng: -73.9680},
  %{plate: "NJ-2303-RM", type: "van", cap: 1500, make: "Ford", model: "Transit", year: 2023,
    lat: 40.7614, lng: -73.9776},
  %{plate: "NY-4501-RM", type: "refrigerated", cap: 3000, make: "Freightliner", model: "MT45", year: 2020,
    lat: 40.6892, lng: -74.0445},
]

vehicles =
  Enum.map(vehicles_data, fn v ->
    case Repo.get_by(Vehicle, fleet_id: fleet.id, plate_number: v.plate) do
      nil ->
        %Vehicle{}
        |> Ecto.Changeset.cast(%{
          fleet_id: fleet.id,
          plate_number: v.plate,
          vehicle_type: v.type,
          capacity_kg: Decimal.new(v.cap),
          make: v.make,
          model: v.model,
          year: v.year,
          fuel_type: "diesel",
          last_position: %Geo.Point{coordinates: {v.lng, v.lat}, srid: 4326},
          last_gps_at: DateTime.utc_now(),
          status: "available"
        }, ~w(fleet_id plate_number vehicle_type capacity_kg make model year fuel_type last_position last_gps_at status)a)
        |> Repo.insert!()

      existing ->
        existing
    end
  end)

Logger.info("Vehicles: #{length(vehicles)} seeded")

# ── Drivers ───────────────────────────────────────────────────────────────────

drivers_data = [
  %{first: "Marcus", last: "Johnson", phone: "+12125550101", license: "CDL-A", emp: "D001"},
  %{first: "Sarah", last: "Chen", phone: "+12125550102", license: "B", emp: "D002"},
  %{first: "David", last: "Okonkwo", phone: "+12125550103", license: "CDL-B", emp: "D003"},
  %{first: "Priya", last: "Patel", phone: "+12125550104", license: "B", emp: "D004"},
]

drivers =
  Enum.map(drivers_data, fn d ->
    case Repo.get_by(Driver, fleet_id: fleet.id, phone: d.phone) do
      nil ->
        %Driver{}
        |> Ecto.Changeset.cast(%{
          fleet_id: fleet.id,
          first_name: d.first,
          last_name: d.last,
          phone: d.phone,
          employee_id: d.emp,
          license_class: d.license,
          license_expiry: Date.add(Date.utc_today(), 365),
          max_shift_hours: Decimal.new("10.0"),
          status: "available",
          total_routes_completed: Enum.random(50..500)
        }, ~w(fleet_id first_name last_name phone employee_id license_class license_expiry max_shift_hours status total_routes_completed)a)
        |> Repo.insert!()

      existing ->
        existing
    end
  end)

Logger.info("Drivers: #{length(drivers)} seeded")

# ── Stops (NYC area delivery locations) ─────────────────────────────────────

stops_data = [
  %{name: "Metro Express Depot", type: "depot", lat: 40.7128, lng: -74.0060,
    addr: "100 Logistics Blvd, Newark, NJ"},
  %{name: "Midtown Distribution Center", type: "pickup", lat: 40.7549, lng: -73.9840,
    addr: "350 W 42nd St, New York, NY 10036"},
  %{name: "Brooklyn Heights Delivery", type: "delivery", lat: 40.6944, lng: -73.9942,
    addr: "85 Hicks St, Brooklyn, NY 11201"},
  %{name: "Flushing Warehouse", type: "delivery", lat: 40.7675, lng: -73.8330,
    addr: "134-20 Northern Blvd, Flushing, NY 11354"},
  %{name: "Staten Island Hub", type: "delivery", lat: 40.6200, lng: -74.0776,
    addr: "2300 Hylan Blvd, Staten Island, NY 10306"},
  %{name: "Long Island City Drop", type: "delivery", lat: 40.7443, lng: -73.9527,
    addr: "21-25 44th Dr, Long Island City, NY 11101"},
  %{name: "Bronx Medical Supply", type: "delivery", lat: 40.8448, lng: -73.8648,
    addr: "1400 Pelham Pkwy S, Bronx, NY 10461"},
  %{name: "JFK Cargo Zone", type: "pickup", lat: 40.6413, lng: -73.7781,
    addr: "Building 261, JFK International Airport, Jamaica, NY 11430"},
]

tomorrow = Date.add(Date.utc_today(), 1)
window_base = DateTime.new!(tomorrow, ~T[08:00:00], "UTC")

stops =
  Enum.map(stops_data, fn s ->
    case Repo.get_by(Stop, fleet_id: fleet.id, name: s.name) do
      nil ->
        %Stop{}
        |> Ecto.Changeset.cast(%{
          fleet_id: fleet.id,
          name: s.name,
          stop_type: s.type,
          location: %Geo.Point{coordinates: {s.lng, s.lat}, srid: 4326},
          address_line1: s.addr,
          country_code: "US",
          demand_kg: if(s.type == "depot", do: Decimal.new(0), else: Decimal.new(Enum.random(100..800))),
          time_window_open: DateTime.add(window_base, Enum.random(0..2) * 3600, :second),
          time_window_close: DateTime.add(window_base, (Enum.random(4..8)) * 3600, :second),
          service_time_s: Enum.random([300, 600, 900]),
          priority: Enum.random(1..10)
        }, ~w(fleet_id name stop_type location address_line1 country_code demand_kg time_window_open time_window_close service_time_s priority)a)
        |> Repo.insert!()

      existing ->
        existing
    end
  end)

Logger.info("Stops: #{length(stops)} seeded")

# ── Sample route (draft) ──────────────────────────────────────────────────────

_route =
  case Repo.get_by(Route, fleet_id: fleet.id, planned_date: tomorrow) do
    nil ->
      %Route{}
      |> Route.create_changeset(%{
        fleet_id: fleet.id,
        name: "Dev Route #{Date.to_string(tomorrow)}",
        planned_date: tomorrow,
        metadata: %{"seeded" => true}
      })
      |> Repo.insert!()

    existing ->
      existing
  end

Logger.info("Seed complete. Login: admin@routemind.dev / Password123!")
