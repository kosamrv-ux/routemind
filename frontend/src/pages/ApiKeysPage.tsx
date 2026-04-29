import React, { useState } from 'react'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { apiClient } from '../api/client'

interface ApiKey {
  id: string
  name: string
  key_prefix: string
  scopes: string[]
  active: boolean
  last_used_at: string | null
  expires_at: string | null
  inserted_at: string
}

interface NewKeyResult {
  id: string
  name: string
  key_prefix: string
  plaintext_key: string
  scopes: string[]
}

const AVAILABLE_SCOPES = [
  'routes:read', 'routes:write',
  'vehicles:read', 'vehicles:write',
  'drivers:read', 'drivers:write',
  'stops:read', 'stops:write',
  'analytics:read',
  'webhooks:manage',
]

export default function ApiKeysPage() {
  const qc = useQueryClient()
  const [showCreate, setShowCreate] = useState(false)
  const [newKey, setNewKey] = useState<NewKeyResult | null>(null)
  const [createName, setCreateName] = useState('')
  const [createScopes, setCreateScopes] = useState<string[]>(['routes:read', 'vehicles:read'])
  const [copied, setCopied] = useState(false)

  const { data: keys = [], isLoading } = useQuery<ApiKey[]>({
    queryKey: ['api-keys'],
    queryFn: () => apiClient.get('/api-keys').then(r => r.data.data),
  })

  const createMutation = useMutation({
    mutationFn: () =>
      apiClient.post('/api-keys', { api_key: { name: createName, scopes: createScopes } }),
    onSuccess: (res) => {
      setNewKey(res.data.data)
      setShowCreate(false)
      setCreateName('')
      qc.invalidateQueries({ queryKey: ['api-keys'] })
    },
  })

  const revokeMutation = useMutation({
    mutationFn: (id: string) => apiClient.delete(`/api-keys/${id}`),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['api-keys'] }),
  })

  const rotateMutation = useMutation({
    mutationFn: (id: string) => apiClient.post(`/api-keys/${id}/rotate`),
    onSuccess: (res) => {
      setNewKey(res.data.data)
      qc.invalidateQueries({ queryKey: ['api-keys'] })
    },
  })

  const toggleScope = (scope: string) =>
    setCreateScopes(prev =>
      prev.includes(scope) ? prev.filter(s => s !== scope) : [...prev, scope]
    )

  const copyKey = () => {
    if (newKey) {
      navigator.clipboard.writeText(newKey.plaintext_key)
      setCopied(true)
      setTimeout(() => setCopied(false), 2000)
    }
  }

  return (
    <div className="max-w-4xl mx-auto p-8 space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="text-2xl font-semibold text-slate-900">API Keys</h1>
        <button
          onClick={() => setShowCreate(true)}
          className="px-4 py-2 bg-blue-600 text-white rounded-lg text-sm hover:bg-blue-700"
        >
          Create key
        </button>
      </div>

      {/* One-time key reveal */}
      {newKey && (
        <div className="bg-amber-50 border border-amber-300 rounded-xl p-5 space-y-3">
          <p className="text-sm font-medium text-amber-800">
            Copy your API key now — it will not be shown again.
          </p>
          <div className="flex items-center gap-2">
            <code className="flex-1 font-mono text-xs bg-white border border-amber-200 rounded-lg px-3 py-2 break-all">
              {newKey.plaintext_key}
            </code>
            <button
              onClick={copyKey}
              className="px-3 py-2 border border-amber-300 rounded-lg text-xs text-amber-800 hover:bg-amber-100 shrink-0"
            >
              {copied ? 'Copied!' : 'Copy'}
            </button>
          </div>
          <button
            onClick={() => setNewKey(null)}
            className="text-xs text-amber-700 hover:underline"
          >
            I've saved it — dismiss
          </button>
        </div>
      )}

      {/* Create form */}
      {showCreate && (
        <div className="bg-white border border-slate-200 rounded-xl p-6 space-y-5">
          <h2 className="text-base font-medium">New API key</h2>
          <div>
            <label className="text-sm text-slate-600 block mb-1">Name</label>
            <input
              className="border border-slate-300 rounded-lg px-3 py-2 text-sm w-full max-w-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
              placeholder="e.g. CI/CD pipeline"
              value={createName}
              onChange={e => setCreateName(e.target.value)}
            />
          </div>
          <div>
            <label className="text-sm text-slate-600 block mb-2">Scopes</label>
            <div className="grid grid-cols-2 gap-2">
              {AVAILABLE_SCOPES.map(scope => (
                <label key={scope} className="flex items-center gap-2 text-sm cursor-pointer">
                  <input
                    type="checkbox"
                    checked={createScopes.includes(scope)}
                    onChange={() => toggleScope(scope)}
                    className="rounded"
                  />
                  <span className="font-mono text-slate-700 text-xs">{scope}</span>
                </label>
              ))}
            </div>
          </div>
          <div className="flex gap-3">
            <button
              onClick={() => createMutation.mutate()}
              disabled={!createName.trim() || createMutation.isPending}
              className="px-4 py-2 bg-blue-600 text-white rounded-lg text-sm hover:bg-blue-700 disabled:opacity-50"
            >
              {createMutation.isPending ? 'Creating…' : 'Create key'}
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

      {/* Key list */}
      {isLoading ? (
        <p className="text-slate-500 text-sm">Loading…</p>
      ) : keys.length === 0 ? (
        <p className="text-slate-500 text-sm">
          No API keys yet. Create one to enable machine-to-machine access.
        </p>
      ) : (
        <div className="space-y-3">
          {keys.map(key => (
            <div
              key={key.id}
              className="bg-white border border-slate-200 rounded-xl p-5 flex items-start justify-between gap-4"
            >
              <div className="space-y-1.5 min-w-0">
                <div className="flex items-center gap-2">
                  <span className="font-medium text-slate-900 text-sm">{key.name}</span>
                  {!key.active && (
                    <span className="text-xs bg-red-100 text-red-700 px-2 py-0.5 rounded-full">
                      Revoked
                    </span>
                  )}
                </div>
                <code className="text-xs font-mono text-slate-500">{key.key_prefix}…</code>
                <div className="flex flex-wrap gap-1">
                  {key.scopes.map(s => (
                    <span
                      key={s}
                      className="text-xs bg-slate-100 text-slate-600 px-2 py-0.5 rounded-full font-mono"
                    >
                      {s}
                    </span>
                  ))}
                </div>
                <div className="text-xs text-slate-400">
                  {key.last_used_at
                    ? `Last used ${new Date(key.last_used_at).toLocaleDateString()}`
                    : 'Never used'}
                  {key.expires_at && ` · Expires ${new Date(key.expires_at).toLocaleDateString()}`}
                </div>
              </div>

              {key.active && (
                <div className="flex gap-2 shrink-0">
                  <button
                    onClick={() => rotateMutation.mutate(key.id)}
                    disabled={rotateMutation.isPending}
                    className="text-xs px-3 py-1.5 border border-slate-300 rounded-lg text-slate-600 hover:bg-slate-50"
                  >
                    Rotate
                  </button>
                  <button
                    onClick={() => {
                      if (confirm(`Revoke "${key.name}"? This cannot be undone.`)) {
                        revokeMutation.mutate(key.id)
                      }
                    }}
                    className="text-xs px-3 py-1.5 border border-red-300 rounded-lg text-red-600 hover:bg-red-50"
                  >
                    Revoke
                  </button>
                </div>
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
