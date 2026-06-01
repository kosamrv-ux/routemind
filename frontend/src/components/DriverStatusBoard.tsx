import React from 'react'
import type { Driver } from '../types'

interface HosStatus {
  driver_id: string
  hours_driven_today: number
  hours_on_duty_today: number
  hours_in_cycle: number
  violations: Array<{
    code: string
    message: string
    severity: 'hard' | 'soft'
  }>
}

interface DriverRow extends Driver {
  hos?: HosStatus
  current_route_id?: string
  current_route_name?: string
}

interface Props {
  drivers: DriverRow[]
  onDriverClick?: (driverId: string) => void
}

function HosBar({ value, max, danger }: { value: number; max: number; danger: boolean }) {
  const pct = Math.min(100, (value / max) * 100)
  const color =
    pct >= 90 ? 'bg-red-500' : pct >= 70 ? 'bg-amber-400' : danger ? 'bg-orange-400' : 'bg-emerald-500'

  return (
    <div className="flex items-center gap-2">
      <div className="flex-1 bg-gray-700 rounded-full h-1.5 overflow-hidden">
        <div className={`${color} h-full transition-all`} style={{ width: `${pct}%` }} />
      </div>
      <span className="text-xs text-gray-400 w-14 text-right">
        {value.toFixed(1)} / {max}h
      </span>
    </div>
  )
}

export default function DriverStatusBoard({ drivers, onDriverClick }: Props) {
  return (
    <div className="overflow-x-auto">
      <table className="w-full text-sm">
        <thead>
          <tr className="text-left text-xs text-gray-500 uppercase tracking-wide border-b border-gray-800">
            <th className="pb-2 pr-4">Driver</th>
            <th className="pb-2 pr-4">Status</th>
            <th className="pb-2 pr-4">Current Route</th>
            <th className="pb-2 pr-4 w-48">Drive (11h)</th>
            <th className="pb-2 pr-4 w-48">Window (14h)</th>
            <th className="pb-2">Cycle (60h)</th>
          </tr>
        </thead>
        <tbody className="divide-y divide-gray-800">
          {drivers.map((driver) => {
            const violations = driver.hos?.violations ?? []
            const hasHard = violations.some((v) => v.severity === 'hard')
            const hasSoft = violations.some((v) => v.severity === 'soft')

            return (
              <tr
                key={driver.id}
                onClick={() => onDriverClick?.(driver.id)}
                className="hover:bg-gray-800/60 cursor-pointer transition-colors"
              >
                <td className="py-3 pr-4">
                  <div className="flex items-center gap-2">
                    {hasHard ? (
                      <span className="w-2 h-2 rounded-full bg-red-500 flex-shrink-0" />
                    ) : hasSoft ? (
                      <span className="w-2 h-2 rounded-full bg-amber-400 flex-shrink-0" />
                    ) : (
                      <span className="w-2 h-2 rounded-full bg-emerald-500 flex-shrink-0" />
                    )}
                    <div>
                      <div className="font-medium text-white">
                        {driver.first_name} {driver.last_name}
                      </div>
                      <div className="text-xs text-gray-500">{driver.license_number}</div>
                    </div>
                  </div>
                </td>

                <td className="py-3 pr-4">
                  <span
                    className={`inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium ${
                      driver.status === 'on_duty'
                        ? 'bg-emerald-900/60 text-emerald-300'
                        : driver.status === 'on_break'
                        ? 'bg-amber-900/60 text-amber-300'
                        : 'bg-gray-800 text-gray-400'
                    }`}
                  >
                    {driver.status?.replace('_', ' ') ?? 'off duty'}
                  </span>
                </td>

                <td className="py-3 pr-4">
                  {driver.current_route_name ? (
                    <span className="text-indigo-400 text-xs">{driver.current_route_name}</span>
                  ) : (
                    <span className="text-gray-600 text-xs">—</span>
                  )}
                </td>

                <td className="py-3 pr-4">
                  {driver.hos ? (
                    <HosBar
                      value={driver.hos.hours_driven_today}
                      max={11}
                      danger={false}
                    />
                  ) : (
                    <span className="text-gray-600">—</span>
                  )}
                </td>

                <td className="py-3 pr-4">
                  {driver.hos ? (
                    <HosBar
                      value={driver.hos.hours_on_duty_today}
                      max={14}
                      danger={driver.hos.hours_on_duty_today >= 12}
                    />
                  ) : (
                    <span className="text-gray-600">—</span>
                  )}
                </td>

                <td className="py-3">
                  {driver.hos ? (
                    <HosBar
                      value={driver.hos.hours_in_cycle}
                      max={60}
                      danger={driver.hos.hours_in_cycle >= 50}
                    />
                  ) : (
                    <span className="text-gray-600">—</span>
                  )}
                </td>
              </tr>
            )
          })}
        </tbody>
      </table>

      {/* Fix (2026-05-30): empty-state was unreachable when table rendered zero rows.
          Moved guard outside table so it renders properly with accessible messaging. */}
      {drivers.length === 0 && (
        <div className="py-12 text-center text-gray-500 text-sm">
          <p className="font-medium">No drivers on duty</p>
          <p className="text-xs mt-1 text-gray-600">
            Drivers will appear here once they start a shift.
          </p>
        </div>
      )}
    </div>
  )
}
