import React, { useEffect, useState } from 'react'

interface StopEta {
  stop_id: string
  stop_address: string
  sequence: number
  eta_at: string  // ISO8601
  confidence: number
  status: 'pending' | 'arrived' | 'completed'
}

interface Props {
  routeName: string
  stops: StopEta[]
  lastUpdated?: string
}

function formatCountdown(etaAt: string): { label: string; urgent: boolean } {
  const diffMs = new Date(etaAt).getTime() - Date.now()
  const urgent = diffMs < 5 * 60 * 1000  // < 5 min

  if (diffMs <= 0) return { label: 'Now', urgent: true }

  const totalSecs = Math.floor(diffMs / 1000)
  const hours = Math.floor(totalSecs / 3600)
  const mins = Math.floor((totalSecs % 3600) / 60)
  const secs = totalSecs % 60

  if (hours > 0) return { label: `${hours}h ${mins}m`, urgent: false }
  if (mins > 0) return { label: `${mins}m ${secs.toString().padStart(2, '0')}s`, urgent }
  return { label: `${secs}s`, urgent: true }
}

function ConfidenceDot({ confidence }: { confidence: number }) {
  const color =
    confidence >= 0.85
      ? 'bg-emerald-500'
      : confidence >= 0.70
      ? 'bg-amber-400'
      : 'bg-red-500'

  return (
    <div className="flex items-center gap-1" title={`Confidence: ${Math.round(confidence * 100)}%`}>
      <span className={`w-1.5 h-1.5 rounded-full ${color}`} />
      <span className="text-xs text-gray-500">{Math.round(confidence * 100)}%</span>
    </div>
  )
}

export default function EtaCountdownPanel({ routeName, stops, lastUpdated }: Props) {
  const [, setTick] = useState(0)

  // Re-render every second for live countdown
  useEffect(() => {
    const interval = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(interval)
  }, [])

  const nextStop = stops.find((s) => s.status === 'pending')
  const remainingStops = stops.filter((s) => s.status === 'pending').length
  const completedStops = stops.filter((s) => s.status === 'completed').length

  return (
    <div className="bg-gray-900 rounded-xl border border-gray-800 overflow-hidden">
      {/* Header */}
      <div className="px-4 py-3 bg-gray-800/60 border-b border-gray-700 flex items-center justify-between">
        <div>
          <h3 className="text-sm font-semibold text-white">{routeName}</h3>
          <p className="text-xs text-gray-500 mt-0.5">
            {completedStops}/{stops.length} stops completed
          </p>
        </div>
        {lastUpdated && (
          <span className="text-xs text-gray-600">
            Updated {new Date(lastUpdated).toLocaleTimeString()}
          </span>
        )}
      </div>

      {/* Progress bar */}
      <div className="h-1 bg-gray-800">
        <div
          className="h-full bg-indigo-500 transition-all duration-500"
          style={{ width: `${(completedStops / stops.length) * 100}%` }}
        />
      </div>

      {/* Next stop highlight */}
      {nextStop && (
        <div className="px-4 py-3 bg-indigo-900/20 border-b border-indigo-800/40">
          <p className="text-xs text-indigo-400 font-medium uppercase tracking-wide mb-1">
            Next Stop
          </p>
          <div className="flex items-center justify-between">
            <div>
              <p className="text-sm text-white font-medium truncate max-w-[200px]">
                {nextStop.stop_address}
              </p>
              <ConfidenceDot confidence={nextStop.confidence} />
            </div>
            {(() => {
              const { label, urgent } = formatCountdown(nextStop.eta_at)
              return (
                <span
                  className={`text-2xl font-mono font-bold ${
                    urgent ? 'text-amber-400 animate-pulse' : 'text-white'
                  }`}
                >
                  {label}
                </span>
              )
            })()}
          </div>
        </div>
      )}

      {/* All stops list */}
      <div className="divide-y divide-gray-800 max-h-64 overflow-y-auto">
        {stops.map((stop) => {
          const done = stop.status === 'completed'
          const { label, urgent } = done
            ? { label: 'Done', urgent: false }
            : formatCountdown(stop.eta_at)

          return (
            <div
              key={stop.stop_id}
              className={`px-4 py-2.5 flex items-center gap-3 ${
                done ? 'opacity-50' : ''
              }`}
            >
              <span className="w-6 h-6 rounded-full bg-gray-800 border border-gray-700 flex items-center justify-center text-xs text-gray-400 flex-shrink-0">
                {stop.sequence}
              </span>
              <p className="flex-1 text-sm text-gray-300 truncate">{stop.stop_address}</p>
              <div className="flex items-center gap-3">
                {!done && <ConfidenceDot confidence={stop.confidence} />}
                <span
                  className={`text-sm font-mono font-semibold ${
                    done
                      ? 'text-emerald-500'
                      : urgent
                      ? 'text-amber-400'
                      : 'text-gray-300'
                  }`}
                >
                  {label}
                </span>
              </div>
            </div>
          )
        })}
      </div>
    </div>
  )
}
