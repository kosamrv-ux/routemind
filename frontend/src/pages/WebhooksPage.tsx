import React, { useState } from 'react'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { apiClient } from '../api/client'
import StatusBadge from '../components/StatusBadge'

interface WebhookSubscription {
  id: string
  url: string
  events: string[]
  active: boolean
  description: string | null
  failure_count: number
  last_triggered_at: string | null
  last_error: string | null
  inserted_at: string
}

const ALL_EVENTS = [
  'route.created', 'route.dispatched', 'route.completed', 'route.failed',
  'vehicle.location_updated', 'vehicle.offline',
  'driver.shift_started', 'driver.shift_ended',
  'stop.arrived', 'stop.departed', 'stop.failed',
  'geofence.entered', 'geofence.exited',
]

export default function WebhooksPage() {
  const qc = useQueryClient()
  const [showCreate, setShowCreate] = useState(false)
  const [url, setUrl] = useState('')
  const [description, setDescription] = useState('')
  const [selectedEvents, setSelectedEvents] = useState<string[]>(['route.completed'])

  const { data: webhooks = [], isLoading } = useQuery<WebhookSubscription[]>({
    queryKey: ['webhooks'],
    queryFn: () => apiClient.get('/webhooks').then(r => r.data.data),
  })

  const createMutation = useMutation({
    mutationFn: () =>
      apiClient.post('/webhooks', {
        webhook: { url, description, events: selectedEvents },
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['webhooks'] })
      setShowCreate(false)
      setUrl('')
      setDescription('')
    },
  })

  const deleteMutation = useMutation({
    mutationFn: (id: string) => apiClient.delete(`/webhooks/${id}`),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['webhooks'] }),
  })

  const toggleEvent = (event: string) =>
    setSelectedEvents(prev =>
      prev.includes(event) ? prev.filter(e => e !== event) : [...prev, event]
    )

  const selectAll = () => setSelectedEvents([...ALL_EVENTS])
  const clearAll = () => setSelectedEvents([])

  return (
    <div className="max-w-4xl mx-auto p-8 space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-semibold text-slate-900">Webhooks</h1>
          <p className="text-sm text-slate-500 mt-1">
            Receive real-time event notifications at your endpoints.
          </p>
        </div>
        <button
          onClick={() => setShowCreate(true)}
          className="px-4 py-2 bg-blue-600 text-white rounded-lg text-sm hover:bg-blue-700"
        >
          Add endpoint
        </button>
      </div>

      {showCreate && (
        <div className="bg-white border border-slate-200 rounded-xl p-6 space-y-5">
          <h2 className="text-base font-medium">New webhook endpoint</h2>

          <div className="space-y-3">
            <div>
              <label className="text-sm text-slate-600 block mb-1">Endpoint URL</label>
              <input
                className="border border-slate-300 rounded-lg px-3 py-2 text-sm w-full focus:outline-none focus:ring-2 focus:ring-blue-500"
                placeholder="https://your-service.example.com/webhooks"
                value={url}
                onChange={e => setUrl(e.target.value)}
              />
            </div>
            <div>
              <label className="text-sm text-slate-600 block mb-1">Description (optional)</label>
              <input
                className="border border-slate-300 rounded-lg px-3 py-2 text-sm w-full focus:outline-none focus:ring-2 focus:ring-blue-500"
                placeholder="e.g. Slack notifications"
                value={description}
                onChange={e => setDescription(e.target.value)}
              />
            </div>
          </div>

          <div>
            <div className="flex items-center justify-between mb-2">
              <label className="text-sm text-slate-600">Events to listen for</label>
              <div className="flex gap-3 text-xs">
                <button onClick={selectAll} className="text-blue-600 hover:underline">Select all</button>
                <button onClick={clearAll} className="text-slate-500 hover:underline">Clear</button>
              </div>
            </div>
            <div className="grid grid-cols-2 gap-1.5">
              {ALL_EVENTS.map(event => (
                <label key={event} className="flex items-center gap-2 text-xs cursor-pointer p-1 rounded hover:bg-slate-50">
                  <input
                    type="checkbox"
                    checked={selectedEvents.includes(event)}
                    onChange={() => toggleEvent(event)}
                    className="rounded"
                  />
                  <span className="font-mono text-slate-700">{event}</span>
                </label>
              ))}
            </div>
          </div>

          <div className="flex gap-3 pt-1">
            <button
              onClick={() => createMutation.mutate()}
              disabled={!url.trim() || selectedEvents.length === 0 || createMutation.isPending}
              className="px-4 py-2 bg-blue-600 text-white rounded-lg text-sm hover:bg-blue-700 disabled:opacity-50"
            >
              {createMutation.isPending ? 'Adding…' : 'Add endpoint'}
            </button>
            <button
              onClick={() => setShowCreate(false)}
              className="px-4 py-2 text-slate-600 hover:text-slate-900 text-sm"
            >
              Cancel
            </button>
          </div>
        </div>
      )}

      {isLoading ? (
        <p className="text-slate-500 text-sm">Loading…</p>
      ) : webhooks.length === 0 ? (
        <div className="text-center py-12 text-slate-500 text-sm">
          No webhook endpoints configured.
        </div>
      ) : (
        <div className="space-y-3">
          {webhooks.map(wh => (
            <div key={wh.id} className="bg-white border border-slate-200 rounded-xl p-5">
              <div className="flex items-start justify-between gap-4">
                <div className="min-w-0 space-y-2">
                  <div className="flex items-center gap-2 flex-wrap">
                    <code className="text-sm font-mono text-slate-800 break-all">{wh.url}</code>
                    <StatusBadge status={wh.active ? 'active' : 'inactive'} />
                    {wh.failure_count > 0 && (
                      <span className="text-xs bg-red-100 text-red-700 px-2 py-0.5 rounded-full">
                        {wh.failure_count} failure{wh.failure_count !== 1 ? 's' : ''}
                      </span>
                    )}
                  </div>
                  {wh.description && (
                    <p className="text-sm text-slate-500">{wh.description}</p>
                  )}
                  <div className="flex flex-wrap gap-1">
                    {wh.events.map(e => (
                      <span key={e} className="text-xs bg-slate-100 text-slate-600 px-2 py-0.5 rounded font-mono">
                        {e}
                      </span>
                    ))}
                  </div>
                  <div className="text-xs text-slate-400">
                    {wh.last_triggered_at
                      ? `Last triggered ${new Date(wh.last_triggered_at).toLocaleString()}`
                      : 'Never triggered'}
                  </div>
                  {wh.last_error && (
                    <p className="text-xs text-red-600 font-mono">{wh.last_error}</p>
                  )}
                </div>

                <button
                  onClick={() => {
                    if (confirm('Remove this webhook endpoint?')) {
                      deleteMutation.mutate(wh.id)
                    }
                  }}
                  className="text-xs px-3 py-1.5 border border-red-200 text-red-600 rounded-lg hover:bg-red-50 shrink-0"
                >
                  Remove
                </button>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
