import { apiGet } from './client'

export interface FleetStats {
  active_vehicles: number
  vehicles_on_route: number
  available_vehicles: number
  drivers_on_shift: number
  routes_today: number
  deliveries_completed_today: number
  on_time_rate_today: number
  avg_optimization_score: number
}

export interface DriverRankEntry {
  rank: number
  driver_id: string
  driver_name: string
  performance_score: number
  deliveries_completed: number
  on_time_rate: number
  avg_stop_service_time_s: number
}

export interface HeatmapGeoJSON {
  type: 'FeatureCollection'
  features: Array<{
    type: 'Feature'
    geometry: { type: 'Point'; coordinates: [number, number] }
    properties: { weight: number }
  }>
}

export async function getFleetSummary(): Promise<FleetStats> {
  const res = await apiGet<{ data: FleetStats }>('/api/v1/analytics/fleet_summary')
  return res.data
}

export async function getDriverRankings(period: 'week' | 'month' = 'week'): Promise<{
  data: DriverRankEntry[]
  meta: { period: string }
}> {
  return apiGet(`/api/v1/analytics/driver_rankings?period=${period}`)
}

export async function getHeatmap(params?: {
  event_type?: 'off_route' | 'delivery' | 'all'
  start_date?: string
  end_date?: string
}): Promise<HeatmapGeoJSON> {
  const qs = new URLSearchParams(params as Record<string, string>).toString()
  return apiGet(`/api/v1/analytics/heatmap${qs ? `?${qs}` : ''}`)
}
