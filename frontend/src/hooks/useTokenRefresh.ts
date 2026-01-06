import { useEffect, useRef } from 'react'
import { useAuthStore } from '../store/authStore'
import { refreshAccessToken } from '../api/auth'

const REFRESH_MARGIN_MS = 5 * 60 * 1000 // refresh 5 minutes before expiry
const TOKEN_LIFETIME_MS = 60 * 60 * 1000 // 1 hour access token lifetime

/**
 * Hook that schedules a silent token refresh before the access token expires.
 *
 * Mount once at app root level (inside <AuthProvider> or <App>).
 * The timer resets whenever a new access token is set.
 */
export function useTokenRefresh() {
  const { accessToken, refreshToken, setTokens, clearAuth } = useAuthStore()
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null)

  useEffect(() => {
    if (!accessToken || !refreshToken) return

    const delay = TOKEN_LIFETIME_MS - REFRESH_MARGIN_MS

    timerRef.current = setTimeout(async () => {
      try {
        const tokens = await refreshAccessToken(refreshToken)
        setTokens(tokens.access_token, tokens.refresh_token)
      } catch {
        // Refresh failed — likely expired; force re-login
        clearAuth()
      }
    }, delay)

    return () => {
      if (timerRef.current) clearTimeout(timerRef.current)
    }
  }, [accessToken, refreshToken, setTokens, clearAuth])
}
