import React from 'react'
import {
  LineChart,
  Line,
  XAxis,
  YAxis,
  CartesianGrid,
  Tooltip,
  Legend,
  ResponsiveContainer,
} from 'recharts'
import { format, parseISO } from 'date-fns'

interface DataPoint {
  date: string        // ISO date string
  on_time_rate: number  // 0–100 percentage
  deliveries: number
  avg_service_time_s: number
}

interface Props {
  data: DataPoint[]
  title?: string
  className?: string
}

/**
 * Line chart for driver/fleet performance metrics over time.
 * Renders on-time rate (%) and delivery count on a dual-axis chart.
 */
export const PerformanceChart: React.FC<Props> = ({
  data,
  title = 'Fleet Performance',
  className = '',
}) => {
  const formatted = data.map((d) => ({
    ...d,
    dateLabel: format(parseISO(d.date), 'MMM d'),
    on_time_rate: Math.round(d.on_time_rate * 10) / 10,
  }))

  return (
    <div className={`bg-white rounded-lg shadow-sm border border-slate-200 p-4 ${className}`}>
      <h3 className="text-sm font-semibold text-slate-700 mb-4">{title}</h3>

      <ResponsiveContainer width="100%" height={220}>
        <LineChart data={formatted} margin={{ top: 4, right: 16, left: 0, bottom: 4 }}>
          <CartesianGrid strokeDasharray="3 3" stroke="#f1f5f9" />
          <XAxis
            dataKey="dateLabel"
            tick={{ fontSize: 11 }}
            tickLine={false}
            axisLine={false}
          />
          <YAxis
            yAxisId="rate"
            domain={[0, 100]}
            tickFormatter={(v) => `${v}%`}
            tick={{ fontSize: 11 }}
            tickLine={false}
            axisLine={false}
            width={38}
          />
          <YAxis
            yAxisId="count"
            orientation="right"
            tick={{ fontSize: 11 }}
            tickLine={false}
            axisLine={false}
            width={32}
          />
          <Tooltip
            contentStyle={{ fontSize: 12, borderRadius: 6 }}
            formatter={(value: number, name: string) => {
              if (name === 'On-Time Rate') return [`${value}%`, name]
              return [value, name]
            }}
          />
          <Legend iconSize={10} wrapperStyle={{ fontSize: 12 }} />
          <Line
            yAxisId="rate"
            type="monotone"
            dataKey="on_time_rate"
            name="On-Time Rate"
            stroke="#10b981"
            strokeWidth={2}
            dot={false}
            activeDot={{ r: 4 }}
          />
          <Line
            yAxisId="count"
            type="monotone"
            dataKey="deliveries"
            name="Deliveries"
            stroke="#6366f1"
            strokeWidth={2}
            dot={false}
            activeDot={{ r: 4 }}
          />
        </LineChart>
      </ResponsiveContainer>
    </div>
  )
}
