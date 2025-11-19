import { useEffect, useRef } from "react";
import { useFleetStore } from "@/store/fleetStore";
import { tokenStorage } from "@/api/client";
import type {
  VehicleMovedEvent,
  EtaUpdatedEvent,
  DriverAlertEvent,
} from "@/types";

const WS_URL = import.meta.env.VITE_WS_URL || "ws://localhost:4000/socket";

interface PhoenixChannel {
  join: () => { receive: (status: string, cb: (resp: unknown) => void) => PhoenixChannel };
  on: (event: string, cb: (payload: unknown) => void) => void;
  leave: () => void;
}

interface PhoenixSocket {
  connect: () => void;
  disconnect: () => void;
  channel: (topic: string, params?: Record<string, unknown>) => PhoenixChannel;
  onOpen: (cb: () => void) => void;
  onClose: (cb: () => void) => void;
  onError: (cb: (err: unknown) => void) => void;
}

declare global {
  interface Window {
    Phoenix?: {
      Socket: new (url: string, opts?: Record<string, unknown>) => PhoenixSocket;
    };
  }
}

/**
 * Connects to the Phoenix Fleet WebSocket channel and wires incoming
 * events to the Zustand fleet store.
 *
 * Uses the phoenix.js client loaded from the backend's socket endpoint.
 * Falls back gracefully if the Phoenix JS library is not available (e.g., tests).
 */
export function useFleetChannel(fleetId: string | null) {
  const channelRef = useRef<PhoenixChannel | null>(null);
  const socketRef = useRef<PhoenixSocket | null>(null);
  const { updateVehiclePosition, addAlert, setChannelStatus, initializePositions } =
    useFleetStore.getState();

  useEffect(() => {
    if (!fleetId) return;
    if (!window.Phoenix) {
      console.warn("Phoenix socket library not loaded — skipping real-time connection");
      return;
    }

    const token = tokenStorage.getAccess();
    if (!token) return;

    setChannelStatus("connecting");

    const socket: PhoenixSocket = new window.Phoenix.Socket(WS_URL, {
      params: { token },
    });

    socket.onOpen(() => setChannelStatus("connected"));
    socket.onClose(() => setChannelStatus("disconnected"));
    socket.onError(() => setChannelStatus("error"));
    socket.connect();

    const channel = socket.channel(`fleet:${fleetId}`, {});

    channel
      .join()
      .receive("ok", (resp: unknown) => {
        console.info("Joined fleet channel", fleetId, resp);
      })
      .receive("error", (err: unknown) => {
        console.error("Failed to join fleet channel", err);
        setChannelStatus("error");
      });

    channel.on("fleet_snapshot", (payload: unknown) => {
      const snap = payload as { vehicles: Array<{
        vehicleId: string;
        lat: number | null;
        lng: number | null;
        speedKmh: number | null;
        headingDeg: number | null;
        routeStatus: string;
      }> };
      if (snap.vehicles) {
        initializePositions(snap.vehicles);
      }
    });

    channel.on("vehicle_moved", (payload: unknown) => {
      updateVehiclePosition(payload as VehicleMovedEvent);
    });

    channel.on("driver_alert", (payload: unknown) => {
      addAlert(payload as DriverAlertEvent);
    });

    channel.on("eta_updated", (_payload: unknown) => {
      // ETA updates are reflected in the route detail query cache
      // No store update needed here unless we want a notification banner
    });

    channelRef.current = channel;
    socketRef.current = socket;

    return () => {
      channelRef.current?.leave();
      socketRef.current?.disconnect();
      setChannelStatus("disconnected");
    };
  }, [fleetId]);
}
