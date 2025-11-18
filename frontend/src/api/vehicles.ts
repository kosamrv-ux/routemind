import { apiGet, apiPost, apiPatch, apiDelete, httpClient } from "./client";
import type {
  Vehicle,
  VehicleLiveState,
  PaginatedResponse,
  GeoPoint,
} from "@/types";

export interface CreateVehicleInput {
  vehicleType: Vehicle["vehicleType"];
  capacityKg: number;
  capacityVolumeM3?: number;
  plateNumber?: string;
  make?: string;
  model?: string;
  year?: number;
  fuelType?: Vehicle["fuelType"];
  vin?: string;
  telematicsDeviceId?: string;
}

export interface UpdateVehicleInput {
  plateNumber?: string;
  make?: string;
  model?: string;
  year?: number;
  capacityKg?: number;
  fuelType?: Vehicle["fuelType"];
  status?: Vehicle["status"];
}

export interface NearbyVehicleResult {
  vehicle: Vehicle;
  distanceM: number;
}

export interface VehicleTrackPoint {
  lat: number;
  lng: number;
  speedKmh: number | null;
  headingDeg: number | null;
  recordedAt: string;
}

// ── API functions ─────────────────────────────────────────────────────────────

export async function listVehicles(params?: {
  status?: Vehicle["status"];
  page?: number;
  perPage?: number;
}): Promise<PaginatedResponse<Vehicle>> {
  const { data } = await httpClient.get<PaginatedResponse<Vehicle>>("/vehicles", {
    params: {
      "filter[status]": params?.status,
      page: params?.page ?? 1,
      per_page: params?.perPage ?? 25,
    },
  });
  return data;
}

export async function getVehicle(id: string): Promise<Vehicle> {
  return apiGet<Vehicle>(`/vehicles/${id}`);
}

export async function getVehicleLocation(id: string): Promise<VehicleLiveState> {
  return apiGet<VehicleLiveState>(`/vehicles/${id}/location`);
}

export async function getVehicleTrack(
  id: string,
  from: string,
  to: string
): Promise<VehicleTrackPoint[]> {
  return apiGet<VehicleTrackPoint[]>(`/vehicles/${id}/track`, { from, to });
}

export async function getNearbyVehicles(params: {
  lat: number;
  lng: number;
  radiusM?: number;
  limit?: number;
}): Promise<NearbyVehicleResult[]> {
  return apiGet<NearbyVehicleResult[]>("/vehicles/nearby", {
    lat: params.lat,
    lng: params.lng,
    radius_m: params.radiusM ?? 50000,
    limit: params.limit ?? 5,
  });
}

export async function createVehicle(input: CreateVehicleInput): Promise<Vehicle> {
  return apiPost<Vehicle>("/vehicles", { vehicle: toSnakeCase(input) });
}

export async function updateVehicle(id: string, input: UpdateVehicleInput): Promise<Vehicle> {
  return apiPatch<Vehicle>(`/vehicles/${id}`, { vehicle: toSnakeCase(input) });
}

export async function retireVehicle(id: string): Promise<void> {
  return apiDelete(`/vehicles/${id}`);
}

// ── Helpers ───────────────────────────────────────────────────────────────────

function toSnakeCase(obj: Record<string, unknown>): Record<string, unknown> {
  return Object.fromEntries(
    Object.entries(obj).map(([key, value]) => [
      key.replace(/[A-Z]/g, (c) => `_${c.toLowerCase()}`),
      value,
    ])
  );
}
