import React from 'react'
import { useParams, Link } from 'react-router-dom'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { getDriver, getDriverPerformance, startShift, endShift } from '../api/drivers'
import { StatusBadge } from '../components/StatusBadge'

export default function DriverDetailPage() {
  const { driverId } = useParams<{ driverId: string }>()
  const qc = useQueryClient()

  const { data: driverRes, isLoading } = useQuery({
    queryKey: ['drivers', driverId],
    queryFn: () => getDriver(driverId!),
    enabled: !!driverId,
  })

  const { data: perfRes } = useQuery({
    queryKey: ['driver-performance', driverId],
    queryFn: () => getDriverPerformance(driverId!),
    enabled: !!driverId,
  })

  const startMutation = useMutation({
    mutationFn: () => startShift(driverId!),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['drivers', driverId] }),
  })

  const endMutation = useMutation({
    mutationFn: () => endShift(driverId!),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['drivers', driverId] }),
  })

  if (isLoading) {
    return <div className="text-sm text-slate-500 p-4">Loading driver...</div>
  }

  const driver = driverRes?.data
  if (!driver) {
    return <div className="text-sm text-red-500 p-4">Driver not found.</div>
  }

  const metrics = perfRes?.data?.metrics

  return (
    <div className="space-y-6 max-w-2xl">
      <div className="flex items-center gap-2">
        <Link to="/drivers" className="text-sm text-indigo-600 hover:underline">
          ← Drivers
        </Link>
      </div>

      <div className="bg-white rounded-lg border border-slate-200 shadow-sm p-6">
        <div className="flex items-start justify-between">
          <div>
            <h1 className="text-xl font-semibold text-slate-800">
              {driver.first_name} {driver.last_name}
            </h1>
            <p className="text-sm text-slate-500 mt-1">{driver.email}</p>
            <p className="text-sm text-slate-500">{driver.phone}</p>
          </div>
          <StatusBadge status={driver.status} />
        </div>

        <dl className="mt-6 grid grid-cols-2 gap-4 text-sm">
          <div>
            <dt className="text-slate-500">License</dt>
            <dd className="font-medium text-slate-800">{driver.license_number}</dd>
          </div>
          <div>
            <dt className="text-slate-500">License Class</dt>
            <dd className="font-medium text-slate-800">{driver.license_class}</dd>
          </div>
          <div>
            <dt className="text-slate-500">License Expiry</dt>
            <dd className="font-medium text-slate-800">{driver.license_expiry}</dd>
          </div>
          <div>
            <dt className="text-slate-500">On Shift</dt>
            <dd className="font-medium text-slate-800">{driver.on_shift ? 'Yes' : 'No'}</dd>
          </div>
          <div>
            <dt className="text-slate-500">Performance Score</dt>
            <dd className="font-medium text-slate-800">
              {driver.performance_score?.toFixed(1) ?? '—'}
            </dd>
          </div>
          <div>
            <dt className="text-slate-500">Total Deliveries</dt>
            <dd className="font-medium text-slate-800">{driver.total_deliveries ?? 0}</dd>
          </div>
        </dl>

        <div className="mt-6 flex gap-3">
          {!driver.on_shift && driver.status === 'active' && (
            <button
              onClick={() => startMutation.mutate()}
              disabled={startMutation.isPending}
              className="px-4 py-2 text-sm bg-emerald-600 text-white rounded hover:bg-emerald-700 disabled:opacity-50"
            >
              Start Shift
            </button>
          )}
          {driver.on_shift && (
            <button
              onClick={() => endMutation.mutate()}
              disabled={endMutation.isPending}
              className="px-4 py-2 text-sm bg-amber-600 text-white rounded hover:bg-amber-700 disabled:opacity-50"
            >
              End Shift
            </button>
          )}
        </div>
      </div>

      {metrics && (
        <div className="bg-white rounded-lg border border-slate-200 shadow-sm p-6">
          <h2 className="text-sm font-semibold text-slate-700 mb-4">Performance Metrics</h2>
          <dl className="grid grid-cols-2 gap-4 text-sm">
            {Object.entries(metrics).map(([key, val]) => (
              <div key={key}>
                <dt className="text-slate-500 capitalize">{key.replace(/_/g, ' ')}</dt>
                <dd className="font-medium text-slate-800">{String(val)}</dd>
              </div>
            ))}
          </dl>
        </div>
      )}
    </div>
  )
}
