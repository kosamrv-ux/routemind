import React, { useState } from 'react'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { apiClient } from '../api/client'
import StatusBadge from '../components/StatusBadge'

interface Organization {
  id: string
  name: string
  slug: string
  plan: 'starter' | 'growth' | 'enterprise'
  sso_enabled: boolean
  sso_provider: string | null
  max_vehicles: number
  max_drivers: number
  member_count: number
  settings: Record<string, unknown>
}

const planLabels: Record<string, string> = {
  starter: 'Starter',
  growth: 'Growth',
  enterprise: 'Enterprise',
}

export default function OrganizationSettingsPage() {
  const qc = useQueryClient()
  const [editName, setEditName] = useState('')
  const [editing, setEditing] = useState(false)
  const [saveError, setSaveError] = useState<string | null>(null)

  const { data: org, isLoading } = useQuery<Organization>({
    queryKey: ['organization'],
    queryFn: () => apiClient.get('/organization').then(r => r.data.data),
    onSuccess: (o) => setEditName(o.name),
  })

  const mutation = useMutation({
    mutationFn: (name: string) =>
      apiClient.patch('/organization', { organization: { name } }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['organization'] })
      setEditing(false)
      setSaveError(null)
    },
    onError: (err: any) => {
      setSaveError(err?.response?.data?.error ?? 'Failed to update organization name.')
    },
  })

  if (isLoading || !org) {
    return (
      <div className="p-8 text-slate-500 text-sm">Loading organization settings…</div>
    )
  }

  return (
    <div className="max-w-3xl mx-auto p-8 space-y-8">
      <h1 className="text-2xl font-semibold text-slate-900">Organization Settings</h1>

      {/* General */}
      <section className="bg-white border border-slate-200 rounded-xl p-6 space-y-5">
        <h2 className="text-base font-medium text-slate-700">General</h2>

        <div className="grid grid-cols-2 gap-4 text-sm">
          <div>
            <span className="text-slate-500">Plan</span>
            <div className="mt-1 font-medium">{planLabels[org.plan] ?? org.plan}</div>
          </div>
          <div>
            <span className="text-slate-500">Slug</span>
            <div className="mt-1 font-mono text-slate-700">{org.slug}</div>
          </div>
          <div>
            <span className="text-slate-500">Members</span>
            <div className="mt-1 font-medium">{org.member_count}</div>
          </div>
          <div>
            <span className="text-slate-500">Vehicle limit</span>
            <div className="mt-1 font-medium">{org.max_vehicles}</div>
          </div>
        </div>

        {/* Editable name */}
        <div className="text-sm">
          <span className="text-slate-500 block mb-1">Organization name</span>
          {editing ? (
            <div className="flex items-center gap-2">
              <input
                className="border border-slate-300 rounded-lg px-3 py-1.5 text-sm w-72 focus:outline-none focus:ring-2 focus:ring-blue-500"
                value={editName}
                onChange={e => setEditName(e.target.value)}
                autoFocus
              />
              <button
                onClick={() => mutation.mutate(editName)}
                disabled={mutation.isPending}
                className="px-3 py-1.5 bg-blue-600 text-white rounded-lg text-sm hover:bg-blue-700 disabled:opacity-50"
              >
                {mutation.isPending ? 'Saving…' : 'Save'}
              </button>
              <button
                onClick={() => { setEditing(false); setEditName(org.name) }}
                className="px-3 py-1.5 text-slate-600 hover:text-slate-900 text-sm"
              >
                Cancel
              </button>
            </div>
          ) : (
            <div className="flex items-center gap-3">
              <span className="font-medium">{org.name}</span>
              <button
                onClick={() => setEditing(true)}
                className="text-blue-600 hover:underline text-xs"
              >
                Edit
              </button>
            </div>
          )}
          {saveError && <p className="text-red-600 mt-1 text-xs">{saveError}</p>}
        </div>
      </section>

      {/* SSO */}
      <section className="bg-white border border-slate-200 rounded-xl p-6 space-y-4">
        <div className="flex items-center justify-between">
          <h2 className="text-base font-medium text-slate-700">Single Sign-On (SSO)</h2>
          <StatusBadge status={org.sso_enabled ? 'active' : 'inactive'} />
        </div>

        {org.plan !== 'enterprise' ? (
          <p className="text-sm text-slate-500">
            SSO is available on the <span className="font-medium">Enterprise</span> plan.{' '}
            <a href="mailto:sales@routemind.io" className="text-blue-600 hover:underline">
              Contact sales
            </a>{' '}
            to upgrade.
          </p>
        ) : (
          <div className="text-sm space-y-2">
            <div className="flex gap-8">
              <div>
                <span className="text-slate-500">Provider</span>
                <div className="mt-1 font-medium capitalize">
                  {org.sso_provider?.replace('_', ' ') ?? '—'}
                </div>
              </div>
              <div>
                <span className="text-slate-500">Status</span>
                <div className="mt-1">
                  {org.sso_enabled ? 'Enabled' : 'Not configured'}
                </div>
              </div>
            </div>
            <p className="text-slate-500 text-xs">
              To configure SSO, contact your customer success manager or see the{' '}
              <a href="/docs/sso" className="text-blue-600 hover:underline">SSO setup guide</a>.
            </p>
          </div>
        )}
      </section>

      {/* Limits */}
      <section className="bg-white border border-slate-200 rounded-xl p-6">
        <h2 className="text-base font-medium text-slate-700 mb-4">Plan limits</h2>
        <div className="space-y-3 text-sm">
          <LimitRow label="Vehicles" used={0} max={org.max_vehicles} />
          <LimitRow label="Drivers" used={0} max={org.max_drivers} />
        </div>
        <p className="text-xs text-slate-400 mt-4">
          Need higher limits?{' '}
          <a href="mailto:sales@routemind.io" className="text-blue-600 hover:underline">
            Talk to sales
          </a>
        </p>
      </section>
    </div>
  )
}

function LimitRow({ label, used, max }: { label: string; used: number; max: number }) {
  const pct = Math.min(100, Math.round((used / max) * 100))
  return (
    <div>
      <div className="flex justify-between mb-1">
        <span className="text-slate-600">{label}</span>
        <span className="text-slate-500 text-xs">{used} / {max}</span>
      </div>
      <div className="h-1.5 bg-slate-100 rounded-full overflow-hidden">
        <div
          className={`h-full rounded-full ${pct > 90 ? 'bg-red-500' : 'bg-blue-500'}`}
          style={{ width: `${pct}%` }}
        />
      </div>
    </div>
  )
}
