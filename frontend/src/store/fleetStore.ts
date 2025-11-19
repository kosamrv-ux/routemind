import { create } from "zustand";
import { subscribeWithSelector } from "zustand/middleware";
import type {
  VehicleMovedEvent,
  EtaUpdatedEvent,
  DriverAlertEvent,
} from "@/types";

interface LiveVehicleState {
  vehicleId: string;
  lat: number;
  lng: number;
  speedKmh: number | null;
  headingDeg: number | null;
  routeStatus: string;
  updatedAt: string;
}

interface FleetStoreState {
  // Live vehicle positions keyed by vehicle_id
  livePositions: Record<string, LiveVehicleState>;
  // Recent driver alerts (last 50)
  alerts: DriverAlertEvent[];
  // WebSocket connection status
  channelStatus: "disconnected" | "connecting" | "connected" | "error";

  // Actions
  updateVehiclePosition: (event: VehicleMovedEvent) => void;
  addAlert: (alert: DriverAlertEvent) => void;
  dismissAlert: (vehicleId: string, timestamp: string) => void;
  setChannelStatus: (status: FleetStoreState["channelStatus"]) => void;
  initializePositions: (
    vehicles: Array<{
      vehicleId: string;
      lat: number | null;
      lng: number | null;
      speedKmh: number | null;
      headingDeg: number | null;
      routeStatus: string;
    }>
  ) => void;
}

export const useFleetStore = create<FleetStoreState>()(
  subscribeWithSelector((set) => ({
    livePositions: {},
    alerts: [],
    channelStatus: "disconnected",

    updateVehiclePosition: (event: VehicleMovedEvent) =>
      set((state) => ({
        livePositions: {
          ...state.livePositions,
          [event.vehicleId]: {
            vehicleId: event.vehicleId,
            lat: event.lat,
            lng: event.lng,
            speedKmh: event.speedKmh,
            headingDeg: event.headingDeg,
            routeStatus: event.routeStatus,
            updatedAt: event.timestamp,
          },
        },
      })),

    addAlert: (alert: DriverAlertEvent) =>
      set((state) => ({
        alerts: [alert, ...state.alerts].slice(0, 50),
      })),

    dismissAlert: (vehicleId: string, timestamp: string) =>
      set((state) => ({
        alerts: state.alerts.filter(
          (a) => !(a.vehicleId === vehicleId && a.timestamp === timestamp)
        ),
      })),

    setChannelStatus: (status) => set({ channelStatus: status }),

    initializePositions: (vehicles) =>
      set(() => ({
        livePositions: Object.fromEntries(
          vehicles
            .filter((v) => v.lat !== null && v.lng !== null)
            .map((v) => [
              v.vehicleId,
              {
                vehicleId: v.vehicleId,
                lat: v.lat!,
                lng: v.lng!,
                speedKmh: v.speedKmh,
                headingDeg: v.headingDeg,
                routeStatus: v.routeStatus,
                updatedAt: new Date().toISOString(),
              },
            ])
        ),
      })),
  }))
);
