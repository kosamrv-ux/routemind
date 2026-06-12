import React, { useEffect, useRef } from 'react'
import StatusBadge from '../StatusBadge'

interface Vehicle {
  id: string
  name: string
  status: 'active' | 'idle' | 'maintenance' | 'offline'
  license_plate: string
  driver_name: string | null
  route_name: string | null
  stops_completed: number
  stops_total: number
  current_location: { lat: number; lng: number; recorded_at: string } | null
  last_speed_kph: number | null
}

interface VehicleSidebarProps {
  vehicles: Vehicle[]
  selectedVehicleId: string | null
  onSelect: (id: string) => void
  isLoading: boolean
}

/**
 * Fix (2026-06-10): The fleet map sidebar didn't scroll to the selected vehicle
 * when clicking a cluster marker on the map caused programmatic selection.
 * The sidebar would remain at the top of the list while the selected vehicle
 * was highlighted but invisible.
 *
 * Also fixed: sidebar overflowed outside its container on small laptop screens
 * (13") because it used `height: 100vh` without accounting for the top nav bar
 * height (64px).  Changed to `calc(100vh - 64px)` and made it sticky.
 */
export default function VehicleSidebar({
  vehicles,
  selectedVehicleId,
  onSelect,
  isLoading,
}: VehicleSidebarProps) {
  const selectedRef = useRef<HTMLDivElement | null>(null)
  const scrollContainerRef = useRef<HTMLDivElement | null>(null)

  // Scroll selected vehicle into view when selection changes programmatically
  useEffect(() => {
    if (selectedVehicleId && selectedRef.current && scrollContainerRef.current) {
      const container = scrollContainerRef.current
      const item = selectedRef.current
      const itemTop = item.offsetTop
      const itemBottom = itemTop + item.offsetHeight
      const containerTop = container.scrollTop
      const containerBottom = containerTop + container.clientHeight

      if (itemTop < containerTop || itemBottom > containerBottom) {
        item.scrollIntoView({ behavior: 'smooth', block: 'nearest' })
      }
    }
  }, [selectedVehicleId])

  const activeCount = vehicles.filter(v => v.status === 'active').length

  return (
    <aside
      className="w-72 shrink-0 bg-white border-r border-slate-200 flex flex-col"
      style={{ height: 'calc(100vh - 64px)', position: 'sticky', top: 64 }}
    >
      {/* Header */}
      <div className="px-4 py-3 border-b border-slate-200 shrink-0">
        <h2 className="font-semibold text-slate-900 text-sm">Fleet</h2>
        <p className="text-xs text-slate-500 mt-0.5">
          {activeCount} active · {vehicles.length} total
        </p>
      </div>

      {/* Vehicle list */}
      <div ref={scrollContainerRef} className="flex-1 overflow-y-auto">
        {isLoading ? (
          <div className="p-4 space-y-3">
            {[1, 2, 3, 4].map(i => (
              <div key={i} className="h-16 bg-slate-100 rounded-lg animate-pulse" />
            ))}
          </div>
        ) : vehicles.length === 0 ? (
          <div className="p-6 text-center text-slate-400 text-sm">
            No vehicles in this fleet.
          </div>
        ) : (
          <div className="py-1">
            {vehicles.map(v => {
              const isSelected = v.id === selectedVehicleId
              return (
                <div
                  key={v.id}
                  ref={isSelected ? selectedRef : null}
                  onClick={() => onSelect(v.id)}
                  className={`
                    mx-2 my-0.5 px-3 py-2.5 rounded-lg cursor-pointer transition-colors
                    ${isSelected
                      ? 'bg-blue-50 border border-blue-200'
                      : 'hover:bg-slate-50 border border-transparent'}
                  `}
                >
                  <div className="flex items-start justify-between gap-2">
                    <div className="min-w-0">
                      <div className="font-medium text-sm text-slate-900 truncate">{v.name}</div>
                      <div className="text-xs text-slate-500 truncate">{v.license_plate}</div>
                    </div>
                    <StatusBadge status={v.status} />
                  </div>

                  {v.route_name && (
                    <div className="mt-1.5 text-xs text-slate-600 truncate">
                      {v.route_name}
                      {v.stops_total > 0 && (
                        <span className="text-slate-400 ml-1">
                          ({v.stops_completed}/{v.stops_total})
                        </span>
                      )}
                    </div>
                  )}

                  {v.driver_name && (
                    <div className="text-xs text-slate-400 truncate">{v.driver_name}</div>
                  )}

                  {v.last_speed_kph !== null && v.last_speed_kph > 0 && (
                    <div className="text-xs text-slate-400 mt-0.5">
                      {Math.round(v.last_speed_kph)} km/h
                    </div>
                  )}
                </div>
              )
            })}
          </div>
        )}
      </div>
    </aside>
  )
}
