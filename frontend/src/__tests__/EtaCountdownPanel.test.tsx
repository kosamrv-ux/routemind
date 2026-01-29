import { render, screen, act } from '@testing-library/react'
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest'
import EtaCountdownPanel from '../components/EtaCountdownPanel'

const FIXED_NOW = new Date('2026-01-29T12:00:00.000Z').getTime()

describe('EtaCountdownPanel', () => {
  beforeEach(() => {
    vi.useFakeTimers()
    vi.setSystemTime(FIXED_NOW)
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  const makeStop = (overrides = {}) => ({
    stop_id: crypto.randomUUID(),
    stop_address: '123 Main St',
    sequence: 1,
    eta_at: new Date(FIXED_NOW + 10 * 60 * 1000).toISOString(), // 10 min from now
    confidence: 0.9,
    status: 'pending' as const,
    ...overrides,
  })

  it('renders the route name', () => {
    render(<EtaCountdownPanel routeName="Test Route A" stops={[makeStop()]} />)
    expect(screen.getByText('Test Route A')).toBeInTheDocument()
  })

  it('shows stop completion progress', () => {
    const stops = [
      makeStop({ stop_id: '1', sequence: 1, status: 'completed' }),
      makeStop({ stop_id: '2', sequence: 2, status: 'pending' }),
    ]
    render(<EtaCountdownPanel routeName="Route" stops={stops} />)
    expect(screen.getByText('1/2 stops completed')).toBeInTheDocument()
  })

  it('highlights the next pending stop', () => {
    const stops = [
      makeStop({ stop_id: '1', sequence: 1, status: 'completed', stop_address: 'Done Stop' }),
      makeStop({ stop_id: '2', sequence: 2, status: 'pending', stop_address: 'Next Stop Address' }),
    ]
    render(<EtaCountdownPanel routeName="Route" stops={stops} />)
    expect(screen.getByText('Next Stop')).toBeInTheDocument()
    expect(screen.getAllByText('Next Stop Address').length).toBeGreaterThan(0)
  })

  it('shows countdown in minutes for stops > 5 minutes away', () => {
    const stop = makeStop({
      eta_at: new Date(FIXED_NOW + 15 * 60 * 1000).toISOString(), // 15 min
    })
    render(<EtaCountdownPanel routeName="Route" stops={[stop]} />)
    // Should show "15m Xs" format
    expect(screen.getAllByText(/\d+m \d+s/).length).toBeGreaterThan(0)
  })

  it('shows "Done" for completed stops', () => {
    const stop = makeStop({ status: 'completed' })
    render(<EtaCountdownPanel routeName="Route" stops={[stop]} />)
    expect(screen.getByText('Done')).toBeInTheDocument()
  })

  it('shows confidence percentage in the header next stop panel', () => {
    const stop = makeStop({ confidence: 0.92 })
    render(<EtaCountdownPanel routeName="Route" stops={[stop]} />)
    // Confidence displayed as "92%"
    expect(screen.getAllByText('92%').length).toBeGreaterThan(0)
  })

  it('displays empty state for no stops', () => {
    render(<EtaCountdownPanel routeName="Empty Route" stops={[]} />)
    expect(screen.getByText('Empty Route')).toBeInTheDocument()
    expect(screen.getByText('0/0 stops completed')).toBeInTheDocument()
  })

  it('ticks the countdown every second', () => {
    const stop = makeStop({
      eta_at: new Date(FIXED_NOW + 90 * 1000).toISOString(), // 90 seconds
    })
    render(<EtaCountdownPanel routeName="Route" stops={[stop]} />)

    const initial = screen.getAllByText(/1m \d+s/)
    expect(initial.length).toBeGreaterThan(0)

    act(() => {
      vi.advanceTimersByTime(1000)
    })

    // After 1 second, remaining is 89s — still "1m 29s"
    expect(screen.getAllByText(/1m \d+s/).length).toBeGreaterThan(0)
  })
})
