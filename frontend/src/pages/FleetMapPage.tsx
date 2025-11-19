import { useEffect, useRef, useCallback } from "react";
import Map, { Marker, Popup, NavigationControl, Source, Layer } from "react-map-gl";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { listVehicles } from "@/api/vehicles";
import { useFleetStore } from "@/store/fleetStore";
import { useFleetChannel } from "@/hooks/useFleetChannel";
import { useAuthStore } from "@/store/authStore";
import type { Vehicle } from "@/types";
import StatusBadge from "@/components/StatusBadge";
import clsx from "clsx";

const MAPBOX_TOKEN = import.meta.env.VITE_MAPBOX_TOKEN || "";

function VehicleMarker({
  vehicleId,
  lat,
  lng,
  headingDeg,
  routeStatus,
  onClick,
}: {
  vehicleId: string;
  lat: number;
  lng: number;
  headingDeg: number | null;
  routeStatus: string;
  onClick: (id: string) => void;
}) {
  const colorMap: Record<string, string> = {
    on_route: "bg-green-500",
    off_route: "bg-red-500",
    idle: "bg-gray-400",
    dispatched: "bg-blue-500",
    unknown: "bg-gray-300",
  };

  const color = colorMap[routeStatus] || "bg-gray-300";

  return (
    <Marker longitude={lng} latitude={lat} anchor="center">
      <button
        onClick={() => onClick(vehicleId)}
        className="relative flex items-center justify-center focus:outline-none"
        title={`Vehicle ${vehicleId.slice(0, 8)}`}
      >
        {/* Direction arrow */}
        {headingDeg !== null && (
          <div
            className="absolute -top-4 text-gray-700 text-xs"
            style={{ transform: `rotate(${headingDeg}deg)` }}
          >
            ▲
          </div>
        )}
        {/* Vehicle dot */}
        <div
          className={clsx(
            "w-4 h-4 rounded-full border-2 border-white shadow-lg transition-colors",
            color
          )}
        />
      </button>
    </Marker>
  );
}

export default function FleetMapPage() {
  const user = useAuthStore((s) => s.user);
  const livePositions = useFleetStore((s) => s.livePositions);
  const channelStatus = useFleetStore((s) => s.channelStatus);
  const [selectedVehicleId, setSelectedVehicleId] = useState<string | null>(null);

  // Load all vehicles for initial positions and metadata
  const vehiclesQuery = useQuery({
    queryKey: ["vehicles", "all"],
    queryFn: () => listVehicles({ perPage: 100 }),
    staleTime: 60_000,
  });

  const vehicleMap = new Map<string, Vehicle>(
    (vehiclesQuery.data?.data ?? []).map((v) => [v.id, v])
  );

  // Connect to fleet channel for live updates
  useFleetChannel(user?.fleetId ?? null);

  const selectedVehicle = selectedVehicleId ? vehicleMap.get(selectedVehicleId) : null;
  const selectedPosition = selectedVehicleId ? livePositions[selectedVehicleId] : null;

  return (
    <div className="relative h-full w-full">
      {/* Map */}
      <Map
        mapboxAccessToken={MAPBOX_TOKEN}
        initialViewState={{
          longitude: -74.006,
          latitude: 40.7128,
          zoom: 10,
        }}
        style={{ width: "100%", height: "100%" }}
        mapStyle="mapbox://styles/mapbox/streets-v12"
      >
        <NavigationControl position="top-right" />

        {/* Live vehicle markers */}
        {Object.values(livePositions).map((pos) => (
          <VehicleMarker
            key={pos.vehicleId}
            vehicleId={pos.vehicleId}
            lat={pos.lat}
            lng={pos.lng}
            headingDeg={pos.headingDeg}
            routeStatus={pos.routeStatus}
            onClick={setSelectedVehicleId}
          />
        ))}

        {/* Selected vehicle popup */}
        {selectedVehicle && selectedPosition && (
          <Popup
            longitude={selectedPosition.lng}
            latitude={selectedPosition.lat}
            anchor="bottom"
            onClose={() => setSelectedVehicleId(null)}
            closeOnClick={false}
            className="rounded-xl shadow-xl"
          >
            <div className="p-3 min-w-48">
              <div className="flex items-center justify-between mb-2">
                <span className="font-semibold text-gray-900 text-sm">
                  {selectedVehicle.plateNumber ?? selectedVehicle.id.slice(0, 8)}
                </span>
                <StatusBadge status={selectedPosition.routeStatus} />
              </div>
              <div className="text-xs text-gray-500 space-y-1">
                <p>
                  <span className="font-medium">Type:</span>{" "}
                  {selectedVehicle.vehicleType.replace("_", " ")}
                </p>
                {selectedPosition.speedKmh !== null && (
                  <p>
                    <span className="font-medium">Speed:</span>{" "}
                    {selectedPosition.speedKmh.toFixed(0)} km/h
                  </p>
                )}
                {selectedVehicle.currentDriver && (
                  <p>
                    <span className="font-medium">Driver:</span>{" "}
                    {selectedVehicle.currentDriver.firstName}{" "}
                    {selectedVehicle.currentDriver.lastName}
                  </p>
                )}
                <p className="text-gray-400">
                  Updated {new Date(selectedPosition.updatedAt).toLocaleTimeString()}
                </p>
              </div>
            </div>
          </Popup>
        )}
      </Map>

      {/* Connection status indicator */}
      <div className="absolute top-4 left-4 z-10">
        <div
          className={clsx(
            "flex items-center gap-2 px-3 py-1.5 rounded-full text-xs font-medium shadow-md",
            {
              "bg-green-100 text-green-800": channelStatus === "connected",
              "bg-yellow-100 text-yellow-800": channelStatus === "connecting",
              "bg-red-100 text-red-800": channelStatus === "error" || channelStatus === "disconnected",
            }
          )}
        >
          <span
            className={clsx("w-2 h-2 rounded-full", {
              "bg-green-500 animate-pulse": channelStatus === "connected",
              "bg-yellow-500 animate-pulse": channelStatus === "connecting",
              "bg-red-500": channelStatus === "error" || channelStatus === "disconnected",
            })}
          />
          {channelStatus === "connected"
            ? `Live — ${Object.keys(livePositions).length} vehicles tracked`
            : channelStatus === "connecting"
            ? "Connecting..."
            : "Disconnected"}
        </div>
      </div>
    </div>
  );
}
