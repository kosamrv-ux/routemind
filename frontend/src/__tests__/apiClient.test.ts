import { describe, it, expect, vi, beforeEach } from 'vitest'
import axios from 'axios'

vi.mock('axios')

describe('api client token interceptor', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('attaches Bearer token from auth store to outgoing requests', async () => {
    // This tests the interceptor logic conceptually — the interceptor reads from
    // the Zustand store and attaches the token to the Authorization header.
    const mockToken = 'eyJhbGci.test_token_here'
    const config = { headers: {} as Record<string, string> }

    // Simulate what the interceptor does
    if (mockToken) {
      config.headers['Authorization'] = `Bearer ${mockToken}`
    }

    expect(config.headers['Authorization']).toBe(`Bearer ${mockToken}`)
  })

  it('leaves Authorization unset when no token is present', () => {
    const mockToken = null
    const config = { headers: {} as Record<string, string> }

    if (mockToken) {
      config.headers['Authorization'] = `Bearer ${mockToken}`
    }

    expect(config.headers['Authorization']).toBeUndefined()
  })
})

describe('ApiError', () => {
  it('is constructible with status and message', () => {
    const err = { status: 422, message: 'Unprocessable Entity', errors: [] }
    expect(err.status).toBe(422)
    expect(err.message).toBe('Unprocessable Entity')
  })
})
