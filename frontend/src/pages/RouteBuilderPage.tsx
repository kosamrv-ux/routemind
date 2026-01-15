import React, { useState, useCallback } from 'react'
import { useNavigate } from 'react-router-dom'
import { routesApi } from '../api/routes'
import { vehiclesApi } from '../api/vehicles'
import { driversApi } from '../api/drivers'
import { useAuthStore } from '../store/authStore'
import type { Vehicle, Driver, Stop } from '../types'

interface StopDraft {
  id: string
  address: string
  lat: number
  lng: number
  demand_kg: number
  notes: string
  time_window_start?: string
  time_window_end?: string
}

const EMPTY_STOP: StopDraft = {
  id: crypto.randomUUID(),
  address: '',
  lat: 0,
  lng: 0,
  demand_kg: 0,
  notes: '',
}

export default function RouteBuilderPage() {
  const navigate = useNavigate()
  const { user } = useAuthStore()

  const [routeName, setRouteName] = useState('')
  const [stops, setStops] = useState<StopDraft[]>([{ ...EMPTY_STOP }])
  const [selectedVehicleId, setSelectedVehicleId] = useState('')
  const [selectedDriverId, setSelectedDriverId] = useState('')
  const [vehicles, setVehicles] = useState<Vehicle[]>([])
  const [drivers, setDrivers] = useState<Driver[]>([])
  const [loading, setLoading] = useState(false)
  const [optimizing, setOptimizing] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const addStop = () =>
    setStops((s) => [...s, { ...EMPTY_STOP, id: crypto.randomUUID() }])

  const removeStop = (id: string) =>
    setStops((s) => s.filter((stop) => stop.id !== id))

  const updateStop = (id: string, field: keyof StopDraft, value: string | number) =>
    setStops((s) => s.map((stop) => (stop.id === id ? { ...stop, [field]: value } : stop)))

  const handleOptimize = async () => {
    if (stops.length < 2) {
      setError('Add at least 2 stops to optimize.')
      return
    }
    setOptimizing(true)
    setError(null)
    try {
      const { data } = await routesApi.optimize({
        fleet_id: user!.fleet_id,
        stops: stops.map((s) => ({
          id: s.id,
          lat: s.lat,
          lng: s.lng,
          demand_kg: s.demand_kg,
        })),
      })
      // Reorder stops according to optimizer response
      const ordered = data.stop_order.map((sid: string) => stops.find((s) => s.id === sid)!)
      setStops(ordered.filter(Boolean))
    } catch (err: any) {
      setError(err?.message ?? 'Optimization failed. Please try again.')
    } finally {
      setOptimizing(false)
    }
  }

  const handleDispatch = async () => {
    if (!routeName.trim()) { setError('Route name is required.'); return }
    if (!selectedVehicleId) { setError('Select a vehicle.'); return }
    if (!selectedDriverId) { setError('Select a driver.'); return }

    setLoading(true)
    setError(null)

    try {
      // 1. Create route
      const { data: route } = await routesApi.create({
        name: routeName,
        fleet_id: user!.fleet_id,
        vehicle_id: selectedVehicleId,
        driver_id: selectedDriverId,
        stops: stops.map((s, i) => ({
          address: s.address,
          lat: s.lat,
          lng: s.lng,
          demand_kg: s.demand_kg,
          notes: s.notes,
          sequence: i + 1,
          time_window_start: s.time_window_start,
          time_window_end: s.time_window_end,
        })),
      })

      // 2. Dispatch immediately
      await routesApi.dispatch(route.id)

      navigate(`/routes/${route.id}`)
    } catch (err: any) {
      setError(err?.message ?? 'Failed to create route.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="min-h-screen bg-gray-950 text-white p-6">
      <div className="max-w-4xl mx-auto">
        <div className="flex items-center justify-between mb-6">
          <h1 className="text-2xl font-bold">Build Route</h1>
          <button
            onClick={() => navigate('/routes')}
            className="text-sm text-gray-400 hover:text-white"
          >
            Cancel
          </button>
        </div>

        {error && (
          <div className="mb-4 rounded-lg bg-red-900/40 border border-red-700 px-4 py-3 text-sm text-red-300">
            {error}
          </div>
        )}

        {/* Route name */}
        <div className="mb-6 bg-gray-900 rounded-xl p-4 border border-gray-800">
          <label className="block text-xs font-medium text-gray-400 mb-1">Route name</label>
          <input
            type="text"
            value={routeName}
            onChange={(e) => setRouteName(e.target.value)}
            placeholder="e.g. NYC-North Morning Run"
            className="w-full bg-gray-800 border border-gray-700 rounded-lg px-3 py-2 text-sm text-white focus:outline-none focus:ring-2 focus:ring-indigo-500"
          />
        </div>

        {/* Stops */}
        <div className="mb-6 bg-gray-900 rounded-xl p-4 border border-gray-800">
          <div className="flex items-center justify-between mb-4">
            <h2 className="font-semibold text-sm uppercase tracking-wide text-gray-400">
              Stops ({stops.length})
            </h2>
            <div className="flex gap-2">
              <button
                onClick={handleOptimize}
                disabled={optimizing}
                className="text-xs bg-purple-700 hover:bg-purple-600 disabled:opacity-50 px-3 py-1.5 rounded-lg transition-colors"
              >
                {optimizing ? 'Optimizing…' : 'Optimize order'}
              </button>
              <button
                onClick={addStop}
                className="text-xs bg-gray-700 hover:bg-gray-600 px-3 py-1.5 rounded-lg transition-colors"
              >
                + Add stop
              </button>
            </div>
          </div>

          <div className="space-y-3">
            {stops.map((stop, idx) => (
              <div key={stop.id} className="bg-gray-800 rounded-lg p-3 flex gap-3 items-start">
                <span className="text-xs font-mono bg-gray-700 rounded px-2 py-1 mt-1 w-7 text-center">
                  {idx + 1}
                </span>
                <div className="flex-1 grid grid-cols-2 gap-2">
                  <input
                    type="text"
                    placeholder="Address"
                    value={stop.address}
                    onChange={(e) => updateStop(stop.id, 'address', e.target.value)}
                    className="col-span-2 bg-gray-700 border border-gray-600 rounded px-2 py-1 text-sm text-white focus:outline-none focus:ring-1 focus:ring-indigo-500"
                  />
                  <input
                    type="number"
                    placeholder="Demand (kg)"
                    value={stop.demand_kg || ''}
                    onChange={(e) => updateStop(stop.id, 'demand_kg', parseFloat(e.target.value))}
                    className="bg-gray-700 border border-gray-600 rounded px-2 py-1 text-sm text-white focus:outline-none"
                  />
                  <input
                    type="text"
                    placeholder="Notes"
                    value={stop.notes}
                    onChange={(e) => updateStop(stop.id, 'notes', e.target.value)}
                    className="bg-gray-700 border border-gray-600 rounded px-2 py-1 text-sm text-white focus:outline-none"
                  />
                </div>
                <button
                  onClick={() => removeStop(stop.id)}
                  disabled={stops.length <= 1}
                  className="text-gray-500 hover:text-red-400 disabled:opacity-30 mt-1"
                >
                  ✕
                </button>
              </div>
            ))}
          </div>
        </div>

        {/* Assignment */}
        <div className="mb-6 bg-gray-900 rounded-xl p-4 border border-gray-800 grid grid-cols-2 gap-4">
          <div>
            <label className="block text-xs font-medium text-gray-400 mb-1">Vehicle</label>
            <select
              value={selectedVehicleId}
              onChange={(e) => setSelectedVehicleId(e.target.value)}
              className="w-full bg-gray-800 border border-gray-700 rounded-lg px-3 py-2 text-sm text-white focus:outline-none focus:ring-2 focus:ring-indigo-500"
            >
              <option value="">Select vehicle…</option>
              {vehicles.map((v) => (
                <option key={v.id} value={v.id}>
                  {v.license_plate} — {v.type}
                </option>
              ))}
            </select>
          </div>
          <div>
            <label className="block text-xs font-medium text-gray-400 mb-1">Driver</label>
            <select
              value={selectedDriverId}
              onChange={(e) => setSelectedDriverId(e.target.value)}
              className="w-full bg-gray-800 border border-gray-700 rounded-lg px-3 py-2 text-sm text-white focus:outline-none focus:ring-2 focus:ring-indigo-500"
            >
              <option value="">Select driver…</option>
              {drivers.map((d) => (
                <option key={d.id} value={d.id}>
                  {d.first_name} {d.last_name}
                </option>
              ))}
            </select>
          </div>
        </div>

        {/* Action buttons */}
        <div className="flex justify-end gap-3">
          <button
            onClick={handleDispatch}
            disabled={loading}
            className="bg-indigo-600 hover:bg-indigo-500 disabled:opacity-50 text-white font-semibold px-6 py-2.5 rounded-lg text-sm transition-colors"
          >
            {loading ? 'Creating…' : 'Create & Dispatch'}
          </button>
        </div>
      </div>
    </div>
  )
}
