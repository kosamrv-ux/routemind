import React, { useState } from 'react'

export type DateRange = {
  start: string  // ISO date string YYYY-MM-DD
  end: string
}

interface DateRangePickerProps {
  value: DateRange
  onChange: (range: DateRange) => void
  maxDays?: number
}

const PRESETS = [
  { label: 'Today', days: 0 },
  { label: 'Last 7 days', days: 7 },
  { label: 'Last 30 days', days: 30 },
  { label: 'Last 90 days', days: 90 },
]

/**
 * Fix (2026-06-02): AnalyticsPage date range picker had two bugs:
 *
 * 1. When the user selected a start date *after* the current end date, the
 *    picker silently kept the old (now-invalid) range, and the analytics API
 *    returned 0 results.  No validation error was shown.
 *
 * 2. Setting start > today for a "future" range crashed with a NaN date
 *    difference in the API query builder (`end - start = negative`).
 *
 * Fixes:
 * - When start > end, auto-advance end to start + 1 day.
 * - Clamp both dates to today as the maximum.
 * - Show inline validation message when range > maxDays.
 */
export default function DateRangePicker({
  value,
  onChange,
  maxDays = 90,
}: DateRangePickerProps) {
  const [error, setError] = useState<string | null>(null)
  const today = new Date().toISOString().slice(0, 10)

  const handleStartChange = (newStart: string) => {
    // Clamp to today
    const clampedStart = newStart > today ? today : newStart
    let end = value.end

    // Auto-advance end if start > end
    if (clampedStart > end) {
      const next = new Date(clampedStart)
      next.setDate(next.getDate() + 1)
      end = next.toISOString().slice(0, 10) > today
        ? today
        : next.toISOString().slice(0, 10)
    }

    validateAndEmit(clampedStart, end)
  }

  const handleEndChange = (newEnd: string) => {
    // Clamp to today
    const clampedEnd = newEnd > today ? today : newEnd
    validateAndEmit(value.start, clampedEnd)
  }

  const validateAndEmit = (start: string, end: string) => {
    const diffDays = Math.round(
      (new Date(end).getTime() - new Date(start).getTime()) / 86_400_000
    )

    if (diffDays < 0) {
      setError('End date must be after start date.')
      return
    }

    if (diffDays > maxDays) {
      setError(`Date range cannot exceed ${maxDays} days.`)
      // Still emit — let the API enforce the limit — but warn the user
    } else {
      setError(null)
    }

    onChange({ start, end })
  }

  const applyPreset = (days: number) => {
    const end = today
    let start: string

    if (days === 0) {
      start = today
    } else {
      const d = new Date()
      d.setDate(d.getDate() - days)
      start = d.toISOString().slice(0, 10)
    }

    setError(null)
    onChange({ start, end })
  }

  return (
    <div className="space-y-2">
      {/* Preset buttons */}
      <div className="flex flex-wrap gap-1.5">
        {PRESETS.map(p => {
          const isActive =
            p.days === 0
              ? value.start === today && value.end === today
              : value.end === today &&
                Math.round(
                  (new Date(today).getTime() - new Date(value.start).getTime()) / 86_400_000
                ) === p.days

          return (
            <button
              key={p.label}
              onClick={() => applyPreset(p.days)}
              className={`
                px-2.5 py-1 text-xs rounded-lg border transition-colors
                ${isActive
                  ? 'bg-blue-600 text-white border-blue-600'
                  : 'bg-white text-slate-600 border-slate-300 hover:border-blue-400'}
              `}
            >
              {p.label}
            </button>
          )
        })}
      </div>

      {/* Date inputs */}
      <div className="flex items-center gap-2">
        <input
          type="date"
          value={value.start}
          max={today}
          onChange={e => handleStartChange(e.target.value)}
          className="border border-slate-300 rounded-lg px-2 py-1.5 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
        />
        <span className="text-slate-400 text-sm">to</span>
        <input
          type="date"
          value={value.end}
          min={value.start}
          max={today}
          onChange={e => handleEndChange(e.target.value)}
          className="border border-slate-300 rounded-lg px-2 py-1.5 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
        />
      </div>

      {error && (
        <p className="text-xs text-red-600">{error}</p>
      )}
    </div>
  )
}
