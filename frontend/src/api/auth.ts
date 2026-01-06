/**
 * Auth API module — login, logout, token refresh, and current-user fetch.
 *
 * Tokens are stored in localStorage via the Zustand authStore and injected
 * into every request by the Axios request interceptor in client.ts.
 */

import { apiClient } from './client'

export interface AuthTokens {
  access_token: string
  refresh_token: string
  expires_in: number
}

export interface AuthUser {
  id: string
  fleet_id: string
  email: string
  first_name: string
  last_name: string
  role: 'super_admin' | 'fleet_admin' | 'dispatcher' | 'driver'
}

export interface LoginResponse {
  data: {
    tokens: AuthTokens
    user: AuthUser
  }
}

export interface RegisterPayload {
  email: string
  password: string
  first_name: string
  last_name: string
  role: 'dispatcher' | 'fleet_admin'
}

// ── Login / Logout ────────────────────────────────────────────────────────

export async function login(email: string, password: string): Promise<LoginResponse> {
  const { data } = await apiClient.post<LoginResponse>('/auth/login', { email, password })
  return data
}

export async function logout(): Promise<void> {
  await apiClient.delete('/auth/logout')
}

// ── Token refresh ─────────────────────────────────────────────────────────

export async function refreshAccessToken(refreshToken: string): Promise<AuthTokens> {
  const { data } = await apiClient.post<{ data: AuthTokens }>('/auth/refresh', {
    refresh_token: refreshToken,
  })
  return data.data
}

// ── Current user ──────────────────────────────────────────────────────────

export async function fetchCurrentUser(): Promise<AuthUser> {
  const { data } = await apiClient.get<{ data: AuthUser }>('/auth/me')
  return data.data
}

// ── Registration ──────────────────────────────────────────────────────────

export async function registerUser(payload: RegisterPayload): Promise<AuthUser> {
  const { data } = await apiClient.post<{ data: AuthUser }>('/users', payload)
  return data.data
}

// ── Password management ───────────────────────────────────────────────────

export async function changePassword(userId: string, newPassword: string): Promise<void> {
  await apiClient.post(`/users/${userId}/password`, { password: newPassword })
}
