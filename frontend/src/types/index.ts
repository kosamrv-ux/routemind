// ── Domain types ─────────────────────────────────────────────────────────────

export interface Fleet {
  id: string;
  name: string;
  slug: string;
  timezone: string;
  countryCode: string;
  depotLocation: GeoPoint | null;
  depotAddress: string | null;
  status: "active" | "suspended" | "cancelled";
  settings: FleetSettings;
  insertedAt: string;
  updatedAt: string;
}

export interface FleetSettings {
  offRouteThresholdM?: number;
  etaBufferPercent?: number;
  webhookUrl?: string;
  webhookEvents?: string[];
}

export interface Vehicle {
  id: string;
  fleetId: string;
  vin: string | null;
  plateNumber: string | null;
  make: string | null;
  model: string | null;
  year: number | null;
  vehicleType: VehicleType;
  capacityKg: number;
  capacityVolumeM3: number | null;
  fuelType: FuelType;
  lastPosition: GeoPoint | null;
  lastGpsAt: string | null;
  currentDriverId: string | null;
  currentRouteId: string | null;
  status: VehicleStatus;
  telematicsDeviceId: string | null;
  insertedAt: string;
  updatedAt: string;
  // Joined relations
  currentDriver?: Driver | null;
}

export type VehicleType = "van" | "box_truck" | "semi" | "flatbed" | "refrigerated" | "motorcycle";
export type VehicleStatus = "available" | "dispatched" | "in_transit" | "maintenance" | "retired";
export type FuelType = "diesel" | "petrol" | "electric" | "hybrid" | "cng";

export interface Driver {
  id: string;
  fleetId: string;
  userId: string | null;
  employeeId: string | null;
  firstName: string;
  lastName: string;
  phone: string;
  licenseNumber: string | null;
  licenseClass: string | null;
  licenseExpiry: string | null;
  maxShiftHours: number;
  status: DriverStatus;
  performanceScore: number | null;
  totalRoutesCompleted: number;
  insertedAt: string;
  updatedAt: string;
}

export type DriverStatus = "available" | "on_shift" | "off_shift" | "suspended";

export interface Stop {
  id: string;
  fleetId: string;
  name: string;
  stopType: StopType;
  location: GeoPoint;
  addressLine1: string | null;
  addressLine2: string | null;
  city: string | null;
  stateProvince: string | null;
  postalCode: string | null;
  countryCode: string | null;
  contactName: string | null;
  contactPhone: string | null;
  demandKg: number;
  timeWindowOpen: string | null;
  timeWindowClose: string | null;
  serviceTimeS: number;
  priority: number;
}

export type StopType = "depot" | "pickup" | "delivery" | "waypoint";

export interface Route {
  id: string;
  fleetId: string;
  name: string | null;
  status: RouteStatus;
  plannedDate: string;
  totalStops: number;
  totalDistanceM: number | null;
  totalDurationS: number | null;
  totalDemandKg: number | null;
  dispatchedAt: string | null;
  completedAt: string | null;
  solveTimeMs: number | null;
  insertedAt: string;
  updatedAt: string;
  segments?: RouteSegment[];
}

export type RouteStatus =
  | "draft"
  | "optimizing"
  | "ready"
  | "dispatched"
  | "in_progress"
  | "completed"
  | "cancelled";

export interface RouteSegment {
  id: string;
  routeId: string;
  vehicleId: string;
  driverId: string | null;
  sequenceNumber: number;
  fromStopId: string;
  toStopId: string;
  distanceM: number;
  durationS: number;
  plannedArrival: string;
  plannedDeparture: string;
  actualArrival: string | null;
  actualDeparture: string | null;
  status: SegmentStatus;
  // Joined relations
  fromStop?: Stop;
  toStop?: Stop;
  vehicle?: Vehicle;
  driver?: Driver;
}

export type SegmentStatus = "pending" | "in_transit" | "arrived" | "departed" | "skipped";

export interface EtaPrediction {
  id: string;
  routeSegmentId: string;
  vehicleId: string;
  stopId: string;
  predictedArrival: string;
  confidenceLow: string;
  confidenceHigh: string;
  delayMinutes: number;
  trigger: "initial" | "gps_update" | "manual" | "traffic";
  predictedAt: string;
}

// ── Geospatial ────────────────────────────────────────────────────────────────

export interface GeoPoint {
  lat: number;
  lng: number;
}

// ── Live telemetry (WebSocket events) ────────────────────────────────────────

export interface VehicleLiveState {
  vehicleId: string;
  lat: number | null;
  lng: number | null;
  speedKmh: number | null;
  headingDeg: number | null;
  routeStatus: "on_route" | "off_route" | "idle" | "unknown";
  recordedAt: string | null;
  source: "live" | "database";
}

export interface VehicleMovedEvent {
  vehicleId: string;
  lat: number;
  lng: number;
  speedKmh: number | null;
  headingDeg: number | null;
  routeStatus: string;
  timestamp: string;
}

export interface EtaUpdatedEvent {
  routeId: string;
  vehicleId: string;
  stopId: string;
  predictedArrival: string;
  delayMinutes: number;
  confidenceLow: string;
  confidenceHigh: string;
}

export interface DriverAlertEvent {
  alertType: "off_route" | "speeding" | "missed_time_window";
  severity: "info" | "warning" | "critical";
  vehicleId: string;
  driverId: string;
  distanceFromRouteM?: number;
  speedKmh?: number;
  timestamp: string;
}

// ── API response wrappers ─────────────────────────────────────────────────────

export interface ApiError {
  code: string;
  field?: string;
  message: string;
}

export interface ApiErrorResponse {
  errors: ApiError[];
}

export interface PaginationMeta {
  totalCount: number;
  page: number;
  perPage: number;
  totalPages: number;
}

export interface PaginatedResponse<T> {
  data: T[];
  meta: PaginationMeta;
}

// ── Auth ──────────────────────────────────────────────────────────────────────

export interface AuthTokens {
  accessToken: string;
  refreshToken: string;
  expiresIn: number;
}

export interface CurrentUser {
  id: string;
  fleetId: string;
  email: string;
  firstName: string;
  lastName: string;
  role: "fleet_admin" | "dispatcher" | "analyst" | "driver";
}

// ── Fleet dashboard stats ─────────────────────────────────────────────────────

export interface FleetStats {
  activeVehicles: number;
  vehiclesOnRoute: number;
  routesToday: number;
  completedToday: number;
  onTimeRate: number;
  pendingOptimization: number;
}
