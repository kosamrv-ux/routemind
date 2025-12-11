import { describe, it, expect } from 'vitest'
import { render, screen } from '@testing-library/react'
import { StatusBadge } from '../components/StatusBadge'

describe('StatusBadge', () => {
  it('renders draft status', () => {
    render(<StatusBadge status="draft" />)
    expect(screen.getByText('draft')).toBeDefined()
  })

  it('renders dispatched status', () => {
    render(<StatusBadge status="dispatched" />)
    expect(screen.getByText('dispatched')).toBeDefined()
  })

  it('renders available status', () => {
    render(<StatusBadge status="available" />)
    expect(screen.getByText('available')).toBeDefined()
  })

  it('renders on_route status', () => {
    render(<StatusBadge status="on_route" />)
    expect(screen.getByText('on_route')).toBeDefined()
  })

  it('renders completed status', () => {
    render(<StatusBadge status="completed" />)
    expect(screen.getByText('completed')).toBeDefined()
  })

  it('renders cancelled status', () => {
    render(<StatusBadge status="cancelled" />)
    expect(screen.getByText('cancelled')).toBeDefined()
  })

  it('renders unknown status without crashing', () => {
    render(<StatusBadge status="unknown_status_xyz" />)
    expect(screen.getByText('unknown_status_xyz')).toBeDefined()
  })
})
