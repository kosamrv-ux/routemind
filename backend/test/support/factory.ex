defmodule Routemind.Factory do
  @moduledoc """
  ExMachina factory for test fixtures.

  Usage:
    fleet = insert(:fleet)
    vehicle = insert(:vehicle, fleet: fleet, vehicle_type: "van")
    driver = insert(:driver, fleet: fleet)
  """

  use ExMachina.Ecto, repo: Routemind.Repo

  alias Routemind.Fleets.Fleet
  alias Routemind.Vehicles.Vehicle
  alias Routemind.Drivers.Driver
  alias Routemind.Routes.Route
  alias Routemind.Stops.Stop
  alias Routemind.Auth.User

  def fleet_factory do
    %Fleet{
      name: Faker.Company.name(),
      slug: Faker.Internet.slug() <> "-#{System.unique_integer([:positive])}",
      timezone: "America/New_York",
      country_code: "US",
      depot_location: %Geo.Point{coordinates: {-74.0060, 40.7128}, srid: 4326},
      depot_address: Faker.Address.street_address(),
      settings: %{
        "off_route_threshold_m" => 500,
        "eta_buffer_percent" => 10
      },
      status: "active"
    }
  end

  def user_factory do
    %User{
      fleet: build(:fleet),
      email: Faker.Internet.email(),
      hashed_password: Bcrypt.hash_pwd_salt("Password123!"),
      first_name: Faker.Person.first_name(),
      last_name: Faker.Person.last_name(),
      role: "dispatcher",
      phone: "+1#{Enum.random(2_000_000_000..9_999_999_999)}",
      status: "active"
    }
  end

  def driver_factory do
    %Driver{
      fleet: build(:fleet),
      first_name: Faker.Person.first_name(),
      last_name: Faker.Person.last_name(),
      phone: "+1#{Enum.random(2_000_000_000..9_999_999_999)}",
      license_number: "DL#{Enum.random(1_000_000..9_999_999)}",
      license_class: "B",
      license_expiry: Date.add(Date.utc_today(), 365),
      max_shift_hours: Decimal.new("10.0"),
      status: "available",
      total_routes_completed: Enum.random(0..500)
    }
  end

  def vehicle_factory do
    %Vehicle{
      fleet: build(:fleet),
      vin: random_vin(),
      plate_number: "#{Enum.random(~w(AA BB CC NY NJ CT))}#{Enum.random(1000..9999)}X",
      make: Enum.random(["Mercedes", "Volvo", "Freightliner", "Kenworth", "Peterbilt"]),
      model: Enum.random(["Sprinter", "FH16", "Cascadia", "T680", "579"]),
      year: Enum.random(2018..2024),
      vehicle_type: Enum.random(~w(van box_truck semi)),
      capacity_kg: Decimal.from_float(Enum.random(500..15000) * 1.0),
      capacity_volume_m3: Decimal.from_float(Enum.random(5..80) * 1.0),
      fuel_type: "diesel",
      last_position: %Geo.Point{
        coordinates: {-74.0060 + :rand.uniform() * 0.5, 40.7128 + :rand.uniform() * 0.3},
        srid: 4326
      },
      last_gps_at: DateTime.add(DateTime.utc_now(), -Enum.random(0..3600), :second),
      status: "available"
    }
  end

  def stop_factory do
    %Stop{
      fleet: build(:fleet),
      name: Faker.Company.name() <> " Warehouse",
      stop_type: Enum.random(~w(pickup delivery depot)),
      location: %Geo.Point{
        coordinates: {-74.0060 + :rand.uniform() * 0.5, 40.7128 + :rand.uniform() * 0.3},
        srid: 4326
      },
      address_line1: Faker.Address.street_address(),
      city: "New York",
      state_province: "NY",
      postal_code: "#{Enum.random(10001..10299)}",
      country_code: "US",
      demand_kg: Decimal.from_float(Enum.random(50..2000) * 1.0),
      time_window_open: DateTime.utc_now() |> DateTime.add(2 * 3600, :second) |> DateTime.truncate(:second),
      time_window_close: DateTime.utc_now() |> DateTime.add(8 * 3600, :second) |> DateTime.truncate(:second),
      service_time_s: Enum.random([180, 300, 600, 900]),
      priority: Enum.random(1..10)
    }
  end

  def route_factory do
    %Route{
      fleet: build(:fleet),
      name: "Route #{Date.utc_today() |> Date.to_string()} ##{Enum.random(1..99)}",
      status: "draft",
      planned_date: Date.add(Date.utc_today(), 1),
      total_stops: 0,
      metadata: %{}
    }
  end

  # ── Helpers ───────────────────────────────────────────────────────────────

  defp random_vin do
    chars = "ABCDEFGHJKLMNPRSTUVWXYZ0123456789"
    1..17
    |> Enum.map(fn _ -> String.at(chars, Enum.random(0..String.length(chars) - 1)) end)
    |> Enum.join()
  end
end
