import { describe, it, expect, beforeEach } from 'vitest'
import { useAuthStore } from '../store/authStore'
import { act } from '@testing-library/react'

// Reset Zustand store between tests
beforeEach(() => {
  useAuthStore.setState({
    token: null,
    refreshToken: null,
    user: null,
    isAuthenticated: false,
    error: null,
  })
})

describe('authStore', () => {
  it('initializes with empty state', () => {
    const state = useAuthStore.getState()
    expect(state.isAuthenticated).toBe(false)
    expect(state.user).toBeNull()
    expect(state.token).toBeNull()
  })

  it('setUser updates authentication state', () => {
    act(() => {
      useAuthStore.getState().setUser(
        { id: 'u1', email: 'test@example.com', first_name: 'Test', last_name: 'User', role: 'dispatcher', fleet_id: 'f1' },
        'access_token_abc',
        'refresh_token_xyz',
      )
    })

    const state = useAuthStore.getState()
    expect(state.isAuthenticated).toBe(true)
    expect(state.token).toBe('access_token_abc')
    expect(state.user?.email).toBe('test@example.com')
  })

  it('logout clears all auth state', () => {
    act(() => {
      useAuthStore.getState().setUser(
        { id: 'u1', email: 'test@example.com', first_name: 'T', last_name: 'U', role: 'dispatcher', fleet_id: 'f1' },
        'token',
        'refresh',
      )
    })

    act(() => {
      useAuthStore.getState().logout()
    })

    const state = useAuthStore.getState()
    expect(state.isAuthenticated).toBe(false)
    expect(state.token).toBeNull()
    expect(state.user).toBeNull()
  })

  it('clearError removes error message', () => {
    act(() => {
      useAuthStore.setState({ error: 'Invalid credentials' })
    })

    act(() => {
      useAuthStore.getState().clearError()
    })

    expect(useAuthStore.getState().error).toBeNull()
  })
})
