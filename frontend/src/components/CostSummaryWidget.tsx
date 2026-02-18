import React from 'react'

interface CostBreakdown {
  total_fuel_usd: number | null
  total_labor_usd: number | null
  total_toll_usd: number | null
  total_other_usd: number | null
  total_fuel_liters: number | null
  total_labor_hours: number | null
  route_count: number
}

interface Props {
  costs: CostBreakdown
  period?: string
  loading?: boolean
}

function formatUSD(value: number | null): string {
  if (value == null) return '—'
  return new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    maximumFractionDigits: 0,
  }).format(value)
}

function formatNumber(value: number | null, decimals = 1): string {
  if (value == null) return '—'
  return value.toFixed(decimals)
}

interface MetricCardProps {
  label: string
  value: string
  sub?: string
  accent?: 'default' | 'green' | 'amber' | 'red'
}

function MetricCard({ label, value, sub, accent = 'default' }: MetricCardProps) {
  const accentColor = {
    default: 'text-white',
    green: 'text-emerald-400',
    amber: 'text-amber-400',
    red: 'text-red-400',
  }[accent]

  return (
    <div className="bg-gray-800 rounded-xl p-4 border border-gray-700">
      <p className="text-xs text-gray-500 uppercase tracking-wide mb-1">{label}</p>
      <p className={`text-2xl font-bold ${accentColor}`}>{value}</p>
      {sub && <p className="text-xs text-gray-600 mt-1">{sub}</p>}
    </div>
  )
}

export default function CostSummaryWidget({ costs, period, loading }: Props) {
  if (loading) {
    return (
      <div className="bg-gray-900 rounded-xl border border-gray-800 p-6 animate-pulse">
        <div className="h-4 bg-gray-800 rounded w-32 mb-4" />
        <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
          {[...Array(4)].map((_, i) => (
            <div key={i} className="h-20 bg-gray-800 rounded-xl" />
          ))}
        </div>
      </div>
    )
  }

  const totalCost =
    (costs.total_fuel_usd ?? 0) +
    (costs.total_labor_usd ?? 0) +
    (costs.total_toll_usd ?? 0) +
    (costs.total_other_usd ?? 0)

  const costPerRoute = costs.route_count > 0 ? totalCost / costs.route_count : null

  const fuelPct = totalCost > 0 && costs.total_fuel_usd
    ? Math.round((costs.total_fuel_usd / totalCost) * 100)
    : null

  const laborPct = totalCost > 0 && costs.total_labor_usd
    ? Math.round((costs.total_labor_usd / totalCost) * 100)
    : null

  return (
    <div className="bg-gray-900 rounded-xl border border-gray-800 p-6">
      <div className="flex items-center justify-between mb-5">
        <h2 className="text-base font-semibold text-white">Fleet Cost Summary</h2>
        {period && <span className="text-xs text-gray-500">{period}</span>}
      </div>

      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4 mb-4">
        <MetricCard
          label="Total Spend"
          value={formatUSD(totalCost)}
          sub={`${costs.route_count} routes`}
        />
        <MetricCard
          label="Cost / Route"
          value={formatUSD(costPerRoute)}
          sub="avg per dispatched route"
        />
        <MetricCard
          label="Fuel"
          value={formatUSD(costs.total_fuel_usd)}
          sub={costs.total_fuel_liters ? `${formatNumber(costs.total_fuel_liters)} L` : undefined}
          accent={fuelPct && fuelPct > 60 ? 'amber' : 'default'}
        />
        <MetricCard
          label="Labor"
          value={formatUSD(costs.total_labor_usd)}
          sub={costs.total_labor_hours ? `${formatNumber(costs.total_labor_hours)} hrs` : undefined}
        />
      </div>

      {/* Cost breakdown bar */}
      {totalCost > 0 && (
        <div className="mt-4">
          <div className="flex text-xs text-gray-500 justify-between mb-1">
            <span>Cost breakdown</span>
            <span>{formatUSD(totalCost)} total</span>
          </div>
          <div className="flex h-2 rounded-full overflow-hidden gap-px">
            {costs.total_fuel_usd && costs.total_fuel_usd > 0 && (
              <div
                className="bg-amber-500"
                style={{ width: `${fuelPct}%` }}
                title={`Fuel: ${fuelPct}%`}
              />
            )}
            {costs.total_labor_usd && costs.total_labor_usd > 0 && (
              <div
                className="bg-indigo-500"
                style={{ width: `${laborPct}%` }}
                title={`Labor: ${laborPct}%`}
              />
            )}
            {(costs.total_toll_usd || costs.total_other_usd) && (
              <div className="bg-gray-600 flex-1" title="Tolls + Other" />
            )}
          </div>
          <div className="flex gap-4 mt-2 text-xs">
            <span className="flex items-center gap-1 text-gray-500">
              <span className="w-2 h-2 rounded-sm bg-amber-500 inline-block" /> Fuel {fuelPct}%
            </span>
            <span className="flex items-center gap-1 text-gray-500">
              <span className="w-2 h-2 rounded-sm bg-indigo-500 inline-block" /> Labor {laborPct}%
            </span>
          </div>
        </div>
      )}
    </div>
  )
}
