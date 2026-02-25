import React, { useEffect, useState } from 'react'
import { apiClient } from '../api/client'

interface MaintenanceRecord {
  id: string
  vehicle_id: string
  license_plate: string
  service_type: string
  performed_at: string
  next_service_km: number | null
  next_service_date: string | null
  cost_usd: number | null
  odometer_km: number | null
  overdue: boolean
  overdue_reason: string | null
}

type Tab = 'upcoming' | 'overdue' | 'history'

function ServiceTypeBadge({ type }: { type: string }) {
  const label = type.replace(/_/g, ' ')
  return (
    <span className="inline-flex items-center px-2 py-0.5 rounded text-xs font-medium bg-gray-800 text-gray-300">
      {label}
    </span>
  )
}

export default function MaintenancePage() {
  const [records, setRecords] = useState<MaintenanceRecord[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [tab, setTab] = useState<Tab>('overdue')

  useEffect(() => {
    ;(async () => {
      setLoading(true)
      setError(null)
      try {
        const { data } = await apiClient.get('/fleet/maintenance')
        setRecords(data.data)
      } catch (err: any) {
        setError(err?.message ?? 'Failed to load maintenance records')
      } finally {
        setLoading(false)
      }
    })()
  }, [])

  const overdue = records.filter((r) => r.overdue)
  const upcoming = records.filter(
    (r) => !r.overdue && (r.next_service_date || r.next_service_km)
  )
  const history = records.filter((r) => !r.next_service_date && !r.next_service_km)

  const activeRecords = tab === 'overdue' ? overdue : tab === 'upcoming' ? upcoming : history

  const tabs: { key: Tab; label: string; count: number; color?: string }[] = [
    { key: 'overdue', label: 'Overdue', count: overdue.length, color: 'text-red-400' },
    { key: 'upcoming', label: 'Upcoming', count: upcoming.length, color: 'text-amber-400' },
    { key: 'history', label: 'History', count: history.length },
  ]

  return (
    <div className="min-h-screen bg-gray-950 text-white p-6">
      <div className="max-w-5xl mx-auto">
        <div className="flex items-center justify-between mb-6">
          <div>
            <h1 className="text-2xl font-bold">Maintenance</h1>
            <p className="text-gray-400 text-sm mt-1">
              Vehicle service schedule and history
            </p>
          </div>
          <a
            href="/maintenance/log"
            className="bg-indigo-600 hover:bg-indigo-500 text-white text-sm font-semibold px-4 py-2 rounded-lg transition-colors"
          >
            Log Service
          </a>
        </div>

        {/* Alert banner for overdue */}
        {overdue.length > 0 && (
          <div className="mb-4 rounded-lg bg-red-900/30 border border-red-800 px-4 py-3 flex items-center gap-3">
            <span className="text-red-400 text-lg">!</span>
            <p className="text-sm text-red-300">
              <span className="font-semibold">{overdue.length} vehicle{overdue.length > 1 ? 's' : ''}</span>{' '}
              have overdue maintenance. Review immediately.
            </p>
          </div>
        )}

        {error && (
          <div className="mb-4 rounded-lg bg-red-900/40 border border-red-700 px-4 py-3 text-sm text-red-300">
            {error}
          </div>
        )}

        {/* Tabs */}
        <div className="flex border-b border-gray-800 mb-4 gap-6">
          {tabs.map((t) => (
            <button
              key={t.key}
              onClick={() => setTab(t.key)}
              className={`pb-3 text-sm font-medium transition-colors ${
                tab === t.key
                  ? 'text-white border-b-2 border-indigo-500'
                  : 'text-gray-500 hover:text-gray-300'
              }`}
            >
              {t.label}
              {t.count > 0 && (
                <span className={`ml-2 text-xs ${t.color ?? 'text-gray-500'}`}>
                  ({t.count})
                </span>
              )}
            </button>
          ))}
        </div>

        {/* Table */}
        <div className="bg-gray-900 rounded-xl border border-gray-800 overflow-hidden">
          {loading ? (
            <div className="p-12 text-center text-gray-600 text-sm">Loading…</div>
          ) : activeRecords.length === 0 ? (
            <div className="p-12 text-center text-gray-600 text-sm">
              No {tab} maintenance records
            </div>
          ) : (
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-gray-800 text-left text-xs text-gray-500 uppercase tracking-wide">
                  <th className="px-4 py-3">Vehicle</th>
                  <th className="px-4 py-3">Service</th>
                  <th className="px-4 py-3">Last Service</th>
                  <th className="px-4 py-3">Next Due</th>
                  <th className="px-4 py-3">Status</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-gray-800">
                {activeRecords.map((r) => (
                  <tr key={r.id} className={`hover:bg-gray-800/50 ${r.overdue ? 'bg-red-900/10' : ''}`}>
                    <td className="px-4 py-3">
                      <div className="font-medium text-white">{r.license_plate}</div>
                      {r.odometer_km != null && (
                        <div className="text-xs text-gray-500">
                          {r.odometer_km.toLocaleString()} km
                        </div>
                      )}
                    </td>
                    <td className="px-4 py-3">
                      <ServiceTypeBadge type={r.service_type} />
                    </td>
                    <td className="px-4 py-3 text-gray-400 text-xs">
                      {new Date(r.performed_at).toLocaleDateString()}
                    </td>
                    <td className="px-4 py-3 text-xs">
                      {r.next_service_date && (
                        <div className={r.overdue ? 'text-red-400' : 'text-gray-300'}>
                          {new Date(r.next_service_date).toLocaleDateString()}
                        </div>
                      )}
                      {r.next_service_km && (
                        <div className="text-gray-500">
                          @ {r.next_service_km.toLocaleString()} km
                        </div>
                      )}
                    </td>
                    <td className="px-4 py-3">
                      {r.overdue ? (
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-xs font-medium bg-red-900/60 text-red-300">
                          Overdue
                        </span>
                      ) : (
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-xs font-medium bg-gray-800 text-gray-400">
                          Scheduled
                        </span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      </div>
    </div>
  )
}
