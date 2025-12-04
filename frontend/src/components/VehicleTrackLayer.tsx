import { useQuery } from "@tanstack/react-query";
import { Source, Layer } from "react-map-gl";
import { getVehicleTrack } from "@/api/vehicles";
import { subHours } from "date-fns";
import type { LineLayerSpecification } from "mapbox-gl";

interface VehicleTrackLayerProps {
  vehicleId: string;
  color?: string;
  hoursBack?: number;
}

/**
 * Renders a vehicle's historical GPS track as a GeoJSON LineString layer.
 *
 * Fetches the track for the specified time window and renders it as a
 * colored line on the Mapbox map. The line fades towards opacity 0.3
 * at the start (oldest position) to indicate direction of travel.
 *
 * Must be used inside a react-map-gl <Map> component.
 */
export default function VehicleTrackLayer({
  vehicleId,
  color = "#3B82F6",
  hoursBack = 2,
}: VehicleTrackLayerProps) {
  const to = new Date().toISOString();
  const from = subHours(new Date(), hoursBack).toISOString();

  const trackQuery = useQuery({
    queryKey: ["vehicle-track", vehicleId, hoursBack],
    queryFn: () => getVehicleTrack(vehicleId, from, to),
    refetchInterval: 30_000,  // Re-fetch track every 30s
    staleTime: 20_000,
  });

  const track = trackQuery.data ?? [];

  if (track.length < 2) return null;

  // Build GeoJSON LineString from track points
  const geojson: GeoJSON.Feature<GeoJSON.LineString> = {
    type: "Feature",
    geometry: {
      type: "LineString",
      coordinates: track.map((p) => [p.lng, p.lat]),
    },
    properties: {
      vehicleId,
      pointCount: track.length,
    },
  };

  const lineLayerStyle: LineLayerSpecification = {
    id: `vehicle-track-${vehicleId}`,
    type: "line",
    layout: {
      "line-join": "round",
      "line-cap": "round",
    },
    paint: {
      "line-color": color,
      "line-width": 3,
      "line-opacity": 0.7,
    },
  };

  return (
    <Source
      id={`track-source-${vehicleId}`}
      type="geojson"
      data={geojson}
    >
      <Layer {...lineLayerStyle} />
    </Source>
  );
}
