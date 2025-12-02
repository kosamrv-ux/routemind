import { apiGet, apiPost, apiPatch, apiDelete, httpClient } from "./client";
import type { Route, RouteSegment, PaginatedResponse } from "@/types";

export interface CreateRouteInput {
  name?: string;
  plannedDate: string;
  stopIds: string[];
  vehicleIds?: string[];
  metadata?: Record<string, unknown>;
}

export interface OptimizeRouteInput extends CreateRouteInput {
  options?: {
    maxSolveSeconds?: number;
    allowPartialSolution?: boolean;
  };
}

// ── API functions ─────────────────────────────────────────────────────────────

export async function listRoutes(params?: {
  status?: Route["status"];
  plannedDate?: string;
  page?: number;
  perPage?: number;
}): Promise<PaginatedResponse<Route>> {
  const { data } = await httpClient.get<PaginatedResponse<Route>>("/routes", {
    params: {
      "filter[status]": params?.status,
      "filter[planned_date]": params?.plannedDate,
      page: params?.page ?? 1,
      per_page: params?.perPage ?? 25,
    },
  });
  return data;
}

export async function getRoute(id: string): Promise<Route> {
  return apiGet<Route>(`/routes/${id}`);
}

export async function getRouteSegments(id: string): Promise<RouteSegment[]> {
  return apiGet<RouteSegment[]>(`/routes/${id}/segments`);
}

export async function optimizeRoute(input: OptimizeRouteInput): Promise<Route> {
  return apiPost<Route>("/routes/optimize", {
    route: {
      name: input.name,
      planned_date: input.plannedDate,
      stop_ids: input.stopIds,
      vehicle_ids: input.vehicleIds,
      metadata: input.metadata,
    },
    options: input.options,
  });
}

export async function dispatchRoute(
  routeId: string,
  vehicleId: string,
  driverId: string
): Promise<Route> {
  return apiPost<Route>(`/routes/${routeId}/dispatch`, {
    vehicle_id: vehicleId,
    driver_id: driverId,
  });
}

export async function completeRoute(routeId: string): Promise<Route> {
  return apiPost<Route>(`/routes/${routeId}/complete`, {});
}

export async function cancelRoute(routeId: string): Promise<Route> {
  return apiPatch<Route>(`/routes/${routeId}`, { route: { status: "cancelled" } });
}
