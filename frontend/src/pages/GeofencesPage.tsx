import React, { useEffect, useState, useCallback } from 'react'
import { apiClient } from '../api/client'

interface Geofence {
  id: string
  name: string
  description: string | null
  trigger_mode: 'enter' | 'exit' | 'both'
  active: boolean
  inserted_at: string
}

type SortField = 'name' | 'trigger_mode' | 'active' | 'inserted_at'

export default function GeofencesPage() {
  const [geofences, setGeofences] = useState<Geofence[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [sortField, setSortField] = useState<SortField>('name')
  const [sortAsc, setSortAsc] = useState(true)
  const [filter, setFilter] = useState('')
  const [deleting, setDeleting] = useState<string | null>(null)

  const fetchGeofences = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const { data } = await apiClient.get('/geofences')
      setGeofences(data.data)
    } catch (err: any) {
      setError(err?.message ?? 'Failed to load geofences')
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    fetchGeofences()
  }, [fetchGeofences])

  const handleDelete = async (id: string, name: string) => {
    if (!confirm(`Delete geofence "${name}"? This cannot be undone.`)) return
    setDeleting(id)
    try {
      await apiClient.delete(`/geofences/${id}`)
      setGeofences((prev) => prev.filter((g) => g.id !== id))
    } catch (err: any) {
      setError(err?.message ?? 'Failed to delete geofence')
    } finally {
      setDeleting(null)
    }
  }

  const handleToggleActive = async (geofence: Geofence) => {
    try {
      const { data } = await apiClient.put(`/geofences/${geofence.id}`, {
        active: !geofence.active,
      })
      setGeofences((prev) => prev.map((g) => (g.id === geofence.id ? data.data : g)))
    } catch (err: any) {
      setError(err?.message ?? 'Failed to update geofence')
    }
  }

  const handleSort = (field: SortField) => {
    if (sortField === field) {
      setSortAsc((a) => !a)
    } else {
      setSortField(field)
      setSortAsc(true)
    }
  }

  const sorted = [...geofences]
    .filter((g) => g.name.toLowerCase().includes(filter.toLowerCase()))
    .sort((a, b) => {
      const av = a[sortField]
      const bv = b[sortField]
      const cmp = String(av).localeCompare(String(bv))
      return sortAsc ? cmp : -cmp
    })

  const SortIcon = ({ field }: { field: SortField }) =>
    sortField === field ? (
      <span className="ml-1 text-indigo-400">{sortAsc ? '↑' : '↓'}</span>
    ) : null

  return (
    <div className="min-h-screen bg-gray-950 text-white p-6">
      <div className="max-w-5xl mx-auto">
        {/* Header */}
        <div className="flex items-center justify-between mb-6">
          <div>
            <h1 className="text-2xl font-bold">Geofences</h1>
            <p className="text-gray-400 text-sm mt-1">
              {geofences.filter((g) => g.active).length} active /{' '}
              {geofences.length} total
            </p>
          </div>
          <a
            href="/geofences/new"
            className="bg-indigo-600 hover:bg-indigo-500 text-white text-sm font-semibold px-4 py-2 rounded-lg transition-colors"
          >
            + New Geofence
          </a>
        </div>

        {error && (
          <div className="mb-4 rounded-lg bg-red-900/40 border border-red-700 px-4 py-3 text-sm text-red-300">
            {error}
          </div>
        )}

        {/* Search */}
        <div className="mb-4">
          <input
            type="text"
            placeholder="Filter by name…"
            value={filter}
            onChange={(e) => setFilter(e.target.value)}
            className="w-full max-w-xs bg-gray-800 border border-gray-700 rounded-lg px-3 py-2 text-sm text-white focus:outline-none focus:ring-2 focus:ring-indigo-500"
          />
        </div>

        {/* Table */}
        <div className="bg-gray-900 rounded-xl border border-gray-800 overflow-hidden">
          {loading ? (
            <div className="p-12 text-center text-gray-600 text-sm">Loading geofences…</div>
          ) : sorted.length === 0 ? (
            <div className="p-12 text-center text-gray-600 text-sm">
              {filter ? 'No geofences match your search.' : 'No geofences created yet.'}
            </div>
          ) : (
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-gray-800 text-left text-xs text-gray-500 uppercase tracking-wide">
                  <th
                    className="px-4 py-3 cursor-pointer hover:text-white"
                    onClick={() => handleSort('name')}
                  >
                    Name <SortIcon field="name" />
                  </th>
                  <th
                    className="px-4 py-3 cursor-pointer hover:text-white"
                    onClick={() => handleSort('trigger_mode')}
                  >
                    Trigger <SortIcon field="trigger_mode" />
                  </th>
                  <th
                    className="px-4 py-3 cursor-pointer hover:text-white"
                    onClick={() => handleSort('active')}
                  >
                    Status <SortIcon field="active" />
                  </th>
                  <th className="px-4 py-3">Created</th>
                  <th className="px-4 py-3" />
                </tr>
              </thead>
              <tbody className="divide-y divide-gray-800">
                {sorted.map((g) => (
                  <tr key={g.id} className="hover:bg-gray-800/50 transition-colors">
                    <td className="px-4 py-3">
                      <div className="font-medium text-white">{g.name}</div>
                      {g.description && (
                        <div className="text-xs text-gray-500 mt-0.5 truncate max-w-xs">
                          {g.description}
                        </div>
                      )}
                    </td>
                    <td className="px-4 py-3">
                      <span className="inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium bg-gray-800 text-gray-300">
                        {g.trigger_mode}
                      </span>
                    </td>
                    <td className="px-4 py-3">
                      <button
                        onClick={() => handleToggleActive(g)}
                        className={`inline-flex items-center gap-1.5 px-2 py-0.5 rounded-full text-xs font-medium transition-colors ${
                          g.active
                            ? 'bg-emerald-900/60 text-emerald-300 hover:bg-emerald-900'
                            : 'bg-gray-800 text-gray-500 hover:bg-gray-700'
                        }`}
                      >
                        <span
                          className={`w-1.5 h-1.5 rounded-full ${
                            g.active ? 'bg-emerald-400' : 'bg-gray-600'
                          }`}
                        />
                        {g.active ? 'Active' : 'Inactive'}
                      </button>
                    </td>
                    <td className="px-4 py-3 text-gray-500 text-xs">
                      {new Date(g.inserted_at).toLocaleDateString()}
                    </td>
                    <td className="px-4 py-3 text-right">
                      <div className="flex items-center justify-end gap-2">
                        <a
                          href={`/geofences/${g.id}/edit`}
                          className="text-xs text-indigo-400 hover:text-indigo-300"
                        >
                          Edit
                        </a>
                        <button
                          onClick={() => handleDelete(g.id, g.name)}
                          disabled={deleting === g.id}
                          className="text-xs text-red-500 hover:text-red-400 disabled:opacity-50"
                        >
                          {deleting === g.id ? 'Deleting…' : 'Delete'}
                        </button>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      </div>
    </div>
  )
}
