import React, { useState } from 'react'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import { apiClient } from '../api/client'

interface Member {
  id: string
  email: string
  name: string
  role: 'owner' | 'admin' | 'member'
  confirmed_at: string | null
  last_sign_in_at: string | null
  inserted_at: string
}

const ROLES = ['member', 'admin'] as const

export default function TeamPage() {
  const qc = useQueryClient()
  const [inviteEmail, setInviteEmail] = useState('')
  const [inviteRole, setInviteRole] = useState<'member' | 'admin'>('member')
  const [showInvite, setShowInvite] = useState(false)
  const [inviteError, setInviteError] = useState<string | null>(null)
  const [inviteSent, setInviteSent] = useState(false)

  const { data: members = [], isLoading } = useQuery<Member[]>({
    queryKey: ['team-members'],
    queryFn: () => apiClient.get('/organization/members').then(r => r.data.data),
  })

  const inviteMutation = useMutation({
    mutationFn: () =>
      apiClient.post('/organization/invites', { invite: { email: inviteEmail, role: inviteRole } }),
    onSuccess: () => {
      setInviteSent(true)
      setInviteEmail('')
      setTimeout(() => { setInviteSent(false); setShowInvite(false) }, 3000)
    },
    onError: (err: any) => {
      setInviteError(err?.response?.data?.error ?? 'Failed to send invite.')
    },
  })

  const updateRoleMutation = useMutation({
    mutationFn: ({ id, role }: { id: string; role: string }) =>
      apiClient.patch(`/organization/members/${id}`, { member: { role } }),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['team-members'] }),
  })

  const removeMutation = useMutation({
    mutationFn: (id: string) => apiClient.delete(`/organization/members/${id}`),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['team-members'] }),
  })

  return (
    <div className="max-w-3xl mx-auto p-8 space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-semibold text-slate-900">Team</h1>
          <p className="text-sm text-slate-500 mt-1">
            Manage who has access to your organization.
          </p>
        </div>
        <button
          onClick={() => setShowInvite(true)}
          className="px-4 py-2 bg-blue-600 text-white rounded-lg text-sm hover:bg-blue-700"
        >
          Invite member
        </button>
      </div>

      {showInvite && (
        <div className="bg-white border border-slate-200 rounded-xl p-6 space-y-4">
          <h2 className="text-base font-medium">Invite a team member</h2>

          {inviteSent ? (
            <div className="text-sm text-green-700 bg-green-50 border border-green-200 rounded-lg p-3">
              Invite sent to {inviteEmail}.
            </div>
          ) : (
            <>
              <div className="flex gap-3">
                <input
                  type="email"
                  placeholder="colleague@company.com"
                  value={inviteEmail}
                  onChange={e => { setInviteEmail(e.target.value); setInviteError(null) }}
                  className="flex-1 border border-slate-300 rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
                <select
                  value={inviteRole}
                  onChange={e => setInviteRole(e.target.value as typeof inviteRole)}
                  className="border border-slate-300 rounded-lg px-3 py-2 text-sm bg-white focus:outline-none focus:ring-2 focus:ring-blue-500"
                >
                  {ROLES.map(r => (
                    <option key={r} value={r}>{r.charAt(0).toUpperCase() + r.slice(1)}</option>
                  ))}
                </select>
              </div>
              {inviteError && <p className="text-xs text-red-600">{inviteError}</p>}
              <div className="flex gap-3">
                <button
                  onClick={() => inviteMutation.mutate()}
                  disabled={!inviteEmail.trim() || inviteMutation.isPending}
                  className="px-4 py-2 bg-blue-600 text-white rounded-lg text-sm hover:bg-blue-700 disabled:opacity-50"
                >
                  {inviteMutation.isPending ? 'Sending…' : 'Send invite'}
                </button>
                <button
                  onClick={() => { setShowInvite(false); setInviteError(null) }}
                  className="px-4 py-2 text-slate-600 hover:text-slate-900 text-sm"
                >
                  Cancel
                </button>
              </div>
            </>
          )}
        </div>
      )}

      {isLoading ? (
        <div className="space-y-2">
          {[1, 2, 3].map(i => (
            <div key={i} className="h-16 bg-slate-100 rounded-xl animate-pulse" />
          ))}
        </div>
      ) : (
        <div className="bg-white border border-slate-200 rounded-xl divide-y divide-slate-100">
          {members.map(member => (
            <div key={member.id} className="flex items-center gap-4 p-4">
              {/* Avatar */}
              <div className="w-9 h-9 rounded-full bg-blue-100 text-blue-700 flex items-center justify-center font-semibold text-sm shrink-0">
                {(member.name || member.email).charAt(0).toUpperCase()}
              </div>

              <div className="flex-1 min-w-0">
                <div className="font-medium text-sm text-slate-900 truncate">
                  {member.name || member.email}
                </div>
                <div className="text-xs text-slate-500 truncate">{member.email}</div>
                {!member.confirmed_at && (
                  <span className="text-xs text-amber-600">Pending invite</span>
                )}
              </div>

              <div className="flex items-center gap-2 shrink-0">
                {member.role === 'owner' ? (
                  <span className="text-xs bg-slate-100 text-slate-600 px-2 py-1 rounded-lg">
                    Owner
                  </span>
                ) : (
                  <select
                    value={member.role}
                    onChange={e => updateRoleMutation.mutate({ id: member.id, role: e.target.value })}
                    className="text-xs border border-slate-200 rounded-lg px-2 py-1 bg-white focus:outline-none"
                  >
                    {ROLES.map(r => (
                      <option key={r} value={r}>{r.charAt(0).toUpperCase() + r.slice(1)}</option>
                    ))}
                  </select>
                )}

                {member.role !== 'owner' && (
                  <button
                    onClick={() => {
                      if (confirm(`Remove ${member.email} from the organization?`)) {
                        removeMutation.mutate(member.id)
                      }
                    }}
                    className="text-xs text-red-500 hover:text-red-700 px-2 py-1"
                  >
                    Remove
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
