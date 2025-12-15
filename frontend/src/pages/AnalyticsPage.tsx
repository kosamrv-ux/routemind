import React, { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { getFleetSummary, getDriverRankings } from '../api/analytics'
import { PerformanceChart } from '../components/PerformanceChart'

type Period = 'week' | 'month'

export default function AnalyticsPage() {
  const [period, setPeriod] = useState<Period>('week')

  const { data: stats, isLoading: statsLoading } = useQuery({
    queryKey: ['analytics', 'fleet-summary'],
    queryFn: getFleetSummary,
    refetchInterval: 60_000,
  })

  const { data: rankings, isLoading: rankingsLoading } = useQuery({
    queryKey: ['analytics', 'driver-rankings', period],
    queryFn: () => getDriverRankings(period),
  })

  // Dummy trend data — in production this would be fetched from a time-series endpoint
  const trendData = Array.from({ length: 14 }, (_, i) => {
    const d = new Date()
    d.setDate(d.getDate() - (13 - i))
    return {
      date: d.toISOString().slice(0, 10),
      on_time_rate: 78 + Math.random() * 18,
      deliveries: Math.floor(40 + Math.random() * 30),
      avg_service_time_s: 180 + Math.random() * 60,
    }
  })

  return (
    <div className="space-y-6">
      <h1 className="text-xl font-semibold text-slate-800">Analytics</h1>

      {/* KPI Row */}
      {statsLoading ? (
        <div className="text-sm text-slate-500">Loading fleet stats...</div>
      ) : (
        <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
          <StatCard label="Active Vehicles" value={stats?.active_vehicles ?? 0} />
          <StatCard label="Drivers on Shift" value={stats?.drivers_on_shift ?? 0} />
          <StatCard
            label="On-Time Rate Today"
            value={`${((stats?.on_time_rate_today ?? 0) * 100).toFixed(1)}%`}
          />
          <StatCard
            label="Deliveries Today"
            value={stats?.deliveries_completed_today ?? 0}
          />
        </div>
      )}

      {/* Trend Chart */}
      <PerformanceChart data={trendData} title="14-Day Performance Trend" />

      {/* Driver Rankings */}
      <div className="bg-white rounded-lg shadow-sm border border-slate-200 p-4">
        <div className="flex items-center justify-between mb-4">
          <h2 className="text-sm font-semibold text-slate-700">Driver Rankings</h2>
          <div className="flex gap-2">
            {(['week', 'month'] as Period[]).map((p) => (
              <button
                key={p}
                onClick={() => setPeriod(p)}
                className={`px-3 py-1 text-xs rounded-full border transition-colors ${
                  period === p
                    ? 'bg-indigo-600 text-white border-indigo-600'
                    : 'bg-white text-slate-600 border-slate-300 hover:border-indigo-400'
                }`}
              >
                {p === 'week' ? 'This Week' : 'This Month'}
              </button>
            ))}
          </div>
        </div>

        {rankingsLoading ? (
          <p className="text-sm text-slate-500">Loading rankings...</p>
        ) : (
          <table className="w-full text-sm">
            <thead>
              <tr className="text-left text-xs text-slate-500 border-b border-slate-100">
                <th className="pb-2 w-8">#</th>
                <th className="pb-2">Driver</th>
                <th className="pb-2 text-right">Score</th>
                <th className="pb-2 text-right">Deliveries</th>
                <th className="pb-2 text-right">On-Time</th>
              </tr>
            </thead>
            <tbody>
              {rankings?.data.map((r) => (
                <tr key={r.driver_id} className="border-b border-slate-50 hover:bg-slate-50">
                  <td className="py-2 text-slate-400">{r.rank}</td>
                  <td className="py-2 font-medium text-slate-800">{r.driver_name}</td>
                  <td className="py-2 text-right">
                    <span
                      className={`font-semibold ${
                        r.performance_score >= 90
                          ? 'text-emerald-600'
                          : r.performance_score >= 70
                          ? 'text-amber-600'
                          : 'text-red-500'
                      }`}
                    >
                      {r.performance_score.toFixed(1)}
                    </span>
                  </td>
                  <td className="py-2 text-right text-slate-600">{r.deliveries_completed}</td>
                  <td className="py-2 text-right text-slate-600">
                    {(r.on_time_rate * 100).toFixed(1)}%
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}

function StatCard({ label, value }: { label: string; value: string | number }) {
  return (
    <div className="bg-white rounded-lg shadow-sm border border-slate-200 p-4">
      <p className="text-xs text-slate-500 mb-1">{label}</p>
      <p className="text-2xl font-bold text-slate-800">{value}</p>
    </div>
  )
}
