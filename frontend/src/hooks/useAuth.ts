import { useCallback } from 'react'
import { useNavigate } from 'react-router-dom'
import { useAuthStore } from '../store/authStore'
import { apiClient } from '../api/client'

type UserRole = 'super_admin' | 'fleet_admin' | 'dispatcher' | 'driver'

/**
 * Convenience hook that exposes auth state and actions with navigation side-effects.
 *
 * @example
 *   const { user, isAuthenticated, hasRole, logout } = useAuth()
 *
 *   if (!hasRole('fleet_admin')) return <Forbidden />
 */
export function useAuth() {
  const navigate = useNavigate()
  const { user, accessToken, setTokens, setUser, clearAuth } = useAuthStore()

  const isAuthenticated = !!accessToken && !!user

  const hasRole = useCallback(
    (roles: UserRole | UserRole[]): boolean => {
      if (!user) return false
      const allowed = Array.isArray(roles) ? roles : [roles]
      return allowed.includes(user.role as UserRole)
    },
    [user]
  )

  const login = useCallback(
    async (email: string, password: string) => {
      const { data } = await apiClient.post('/auth/login', { email, password })
      const { tokens, user: userData } = data.data
      setTokens(tokens.access_token, tokens.refresh_token)
      setUser(userData)
      navigate('/dashboard')
    },
    [navigate, setTokens, setUser]
  )

  const logout = useCallback(async () => {
    try {
      await apiClient.delete('/auth/logout')
    } catch {
      // Best effort — clear local state regardless
    } finally {
      clearAuth()
      navigate('/login')
    }
  }, [navigate, clearAuth])

  const refreshTokens = useCallback(async () => {
    const { refreshToken } = useAuthStore.getState()
    if (!refreshToken) throw new Error('No refresh token available')

    const { data } = await apiClient.post('/auth/refresh', {
      refresh_token: refreshToken,
    })
    const { access_token, refresh_token } = data.data
    setTokens(access_token, refresh_token)
    return access_token
  }, [setTokens])

  return {
    user,
    accessToken,
    isAuthenticated,
    hasRole,
    login,
    logout,
    refreshTokens,
  }
}
