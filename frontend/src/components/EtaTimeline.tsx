import React from 'react'
import { format, parseISO } from 'date-fns'
import type { EtaPrediction } from '../types'

interface Props {
  predictions: EtaPrediction[]
  className?: string
}

/**
 * Renders a vertical timeline of ETA predictions for route segments.
 *
 * Each row shows the stop sequence number, predicted arrival time,
 * confidence interval range, and a color-coded on-time indicator
 * (green = arrival within time window, amber = late, grey = no window set).
 */
export const EtaTimeline: React.FC<Props> = ({ predictions, className = '' }) => {
  if (!predictions.length) {
    return (
      <div className={`text-sm text-slate-500 italic ${className}`}>
        No ETA predictions available yet.
      </div>
    )
  }

  return (
    <ol className={`relative border-l border-slate-200 ml-3 ${className}`}>
      {predictions.map((pred, idx) => {
        const eta = parseISO(pred.predicted_arrival_at)
        const etaLabel = format(eta, 'HH:mm')
        const earlyLabel = pred.confidence_interval_low
          ? format(parseISO(pred.confidence_interval_low), 'HH:mm')
          : null
        const lateLabel = pred.confidence_interval_high
          ? format(parseISO(pred.confidence_interval_high), 'HH:mm')
          : null

        const onTime = pred.is_on_time
        const dotColor =
          onTime === true
            ? 'bg-emerald-500'
            : onTime === false
            ? 'bg-amber-500'
            : 'bg-slate-400'

        return (
          <li key={pred.id ?? idx} className="mb-6 ml-6">
            <span
              className={`absolute -left-3 flex h-6 w-6 items-center justify-center rounded-full ring-4 ring-white ${dotColor}`}
            >
              <span className="text-xs font-bold text-white">{pred.stop_sequence}</span>
            </span>

            <div className="flex flex-col gap-0.5">
              <p className="text-sm font-semibold text-slate-800">
                Stop {pred.stop_sequence}{' '}
                <span className="font-normal text-slate-500">— ETA {etaLabel}</span>
              </p>

              {earlyLabel && lateLabel && (
                <p className="text-xs text-slate-500">
                  Range: {earlyLabel} – {lateLabel}
                </p>
              )}

              {pred.model_version && (
                <p className="text-xs text-slate-400">Model: {pred.model_version}</p>
              )}
            </div>
          </li>
        )
      })}
    </ol>
  )
}
