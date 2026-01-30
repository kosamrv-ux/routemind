defmodule Routemind.GeofenceFixtures do
  @moduledoc """
  Test fixtures for geofence-related tests.
  Provides pre-built GeoJSON polygons for common NYC area test geofences.
  """

  @doc "A polygon covering roughly the Manhattan financial district."
  def financial_district_polygon do
    %Geo.Polygon{
      coordinates: [
        [
          {-74.0170, 40.7005},
          {-74.0090, 40.6995},
          {-74.0020, 40.7055},
          {-74.0065, 40.7085},
          {-74.0135, 40.7080},
          {-74.0170, 40.7005}
        ]
      ],
      srid: 4326
    }
  end

  @doc "A small polygon covering the Brooklyn Navy Yard depot area."
  def navy_yard_depot_polygon do
    %Geo.Polygon{
      coordinates: [
        [
          {-73.9740, 40.7000},
          {-73.9660, 40.7000},
          {-73.9660, 40.7060},
          {-73.9740, 40.7060},
          {-73.9740, 40.7000}
        ]
      ],
      srid: 4326
    }
  end

  @doc "Valid geofence attributes for the financial district."
  def valid_geofence_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        "name" => "Financial District Zone",
        "description" => "Lower Manhattan delivery zone",
        "boundary" => financial_district_polygon(),
        "trigger_mode" => "both",
        "active" => true
      },
      overrides
    )
  end

  @doc "A Geo.Point known to be INSIDE the financial district polygon."
  def inside_financial_district do
    # Broad Street, Manhattan
    %Geo.Point{coordinates: {-74.0110, 40.7050}, srid: 4326}
  end

  @doc "A Geo.Point known to be OUTSIDE the financial district polygon."
  def outside_financial_district do
    # Midtown Manhattan
    %Geo.Point{coordinates: {-73.9857, 40.7484}, srid: 4326}
  end
end
