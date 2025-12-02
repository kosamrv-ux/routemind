import { apiGet, apiPost, apiPatch, httpClient } from "./client";
import type { Driver, PaginatedResponse } from "@/types";

export interface CreateDriverInput {
  firstName: string;
  lastName: string;
  phone: string;
  employeeId?: string;
  licenseClass?: string;
  licenseExpiry?: string;
  maxShiftHours?: number;
}

export interface DriverPerformanceMetrics {
  shiftCount: number;
  totalStops: number;
  avgOnTimeRate: number | null;
  totalDriveMinutes: number | null;
  totalDistanceKm: number | null;
}

// ── API functions ─────────────────────────────────────────────────────────────

export async function listDrivers(params?: {
  page?: number;
  perPage?: number;
  status?: Driver["status"];
}): Promise<PaginatedResponse<Driver>> {
  const { data } = await httpClient.get<PaginatedResponse<Driver>>("/drivers", {
    params: {
      page: params?.page ?? 1,
      per_page: params?.perPage ?? 25,
      "filter[status]": params?.status,
    },
  });
  return data;
}

export async function getDriver(id: string): Promise<Driver> {
  return apiGet<Driver>(`/drivers/${id}`);
}

export async function createDriver(input: CreateDriverInput): Promise<Driver> {
  return apiPost<Driver>("/drivers", { driver: toSnakeCase(input) });
}

export async function updateDriver(
  id: string,
  input: Partial<CreateDriverInput>
): Promise<Driver> {
  return apiPatch<Driver>(`/drivers/${id}`, { driver: toSnakeCase(input) });
}

export async function getDriverPerformance(
  id: string
): Promise<DriverPerformanceMetrics> {
  return apiGet<DriverPerformanceMetrics>(`/drivers/${id}/performance`);
}

export async function startShift(
  driverId: string,
  vehicleId: string
): Promise<Driver> {
  return apiPost<Driver>(`/drivers/${driverId}/shifts/start`, { vehicle_id: vehicleId });
}

export async function endShift(driverId: string): Promise<Driver> {
  return apiPost<Driver>(`/drivers/${driverId}/shifts/end`, {});
}

// ── Helpers ───────────────────────────────────────────────────────────────────

function toSnakeCase(obj: Record<string, unknown>): Record<string, unknown> {
  return Object.fromEntries(
    Object.entries(obj)
      .filter(([, v]) => v !== undefined)
      .map(([key, value]) => [
        key.replace(/[A-Z]/g, (c) => `_${c.toLowerCase()}`),
        value,
      ])
  );
}
