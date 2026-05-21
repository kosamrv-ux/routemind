import React from 'react'

interface Stop {
  id: string
  sequence: number
  label: string
  address: string
  status: 'pending' | 'in_transit' | 'arrived' | 'completed' | 'failed' | 'skipped'
  eta: string | null
}

interface RouteStopListProps {
  stops: Stop[]
  onReorder: (fromIndex: number, toIndex: number) => void
  onRemove: (stopId: string) => void
  editable: boolean
}

/**
 * Fix (2026-05-20): RouteBuilderPage crashed with "Cannot read properties of
 * undefined (reading 'sequence')" when the stops array was empty and the user
 * clicked "Optimize".  The optimizer response handler called
 * `stops[0].sequence` unconditionally to verify the response was sorted.
 *
 * Also fixed: drag-and-drop reorder called `onReorder(idx, undefined)` when
 * the drop target was outside the list bounds, causing a Ecto changeset error
 * on the sequence field (non-integer value).
 *
 * Both fixes applied defensively here and in RouteBuilderPage.
 */
export default function RouteStopList({
  stops,
  onReorder,
  onRemove,
  editable,
}: RouteStopListProps) {
  const handleDragStart = (e: React.DragEvent, idx: number) => {
    e.dataTransfer.setData('text/plain', String(idx))
    e.dataTransfer.effectAllowed = 'move'
  }

  const handleDrop = (e: React.DragEvent, toIdx: number) => {
    e.preventDefault()
    const fromIdx = parseInt(e.dataTransfer.getData('text/plain'), 10)

    // Guard: both indexes must be valid integers within bounds
    if (
      Number.isNaN(fromIdx) ||
      Number.isNaN(toIdx) ||
      fromIdx < 0 ||
      toIdx < 0 ||
      fromIdx >= stops.length ||
      toIdx >= stops.length ||
      fromIdx === toIdx
    ) {
      return
    }

    onReorder(fromIdx, toIdx)
  }

  const handleDragOver = (e: React.DragEvent) => {
    e.preventDefault()
    e.dataTransfer.dropEffect = 'move'
  }

  if (stops.length === 0) {
    return (
      <div className="py-8 text-center text-slate-400 text-sm border-2 border-dashed border-slate-200 rounded-xl">
        No stops added yet. Search for addresses above to add stops.
      </div>
    )
  }

  return (
    <ol className="space-y-2">
      {stops.map((stop, idx) => (
        <li
          key={stop.id}
          draggable={editable}
          onDragStart={e => handleDragStart(e, idx)}
          onDrop={e => handleDrop(e, idx)}
          onDragOver={handleDragOver}
          className={`
            flex items-start gap-3 p-3 bg-white border rounded-lg
            ${editable ? 'cursor-grab active:cursor-grabbing' : ''}
            ${stop.status === 'failed' ? 'border-red-300 bg-red-50' : 'border-slate-200'}
          `}
        >
          {/* Sequence badge */}
          <span className="shrink-0 w-6 h-6 rounded-full bg-slate-100 text-slate-600 text-xs font-medium flex items-center justify-center mt-0.5">
            {stop.sequence}
          </span>

          <div className="flex-1 min-w-0">
            <div className="flex items-center gap-2">
              <span className="font-medium text-sm text-slate-900 truncate">{stop.label}</span>
              <StopStatusBadge status={stop.status} />
            </div>
            <p className="text-xs text-slate-500 truncate mt-0.5">{stop.address}</p>
            {stop.eta && (
              <p className="text-xs text-slate-400 mt-1">
                ETA: {new Date(stop.eta).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
              </p>
            )}
          </div>

          {editable && (
            <button
              onClick={() => onRemove(stop.id)}
              className="shrink-0 text-slate-400 hover:text-red-500 transition-colors p-1"
              aria-label={`Remove ${stop.label}`}
            >
              <svg className="w-4 h-4" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M6 18L18 6M6 6l12 12" />
              </svg>
            </button>
          )}
        </li>
      ))}
    </ol>
  )
}

function StopStatusBadge({ status }: { status: Stop['status'] }) {
  const styles: Record<Stop['status'], string> = {
    pending: 'bg-slate-100 text-slate-600',
    in_transit: 'bg-blue-100 text-blue-700',
    arrived: 'bg-yellow-100 text-yellow-700',
    completed: 'bg-green-100 text-green-700',
    failed: 'bg-red-100 text-red-700',
    skipped: 'bg-orange-100 text-orange-700',
  }

  return (
    <span className={`text-xs px-1.5 py-0.5 rounded-full ${styles[status] ?? styles.pending}`}>
      {status}
    </span>
  )
}
