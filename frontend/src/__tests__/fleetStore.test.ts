import { describe, it, expect, beforeEach } from 'vitest'
import { useFleetStore } from '../store/fleetStore'
import { act } from '@testing-library/react'

beforeEach(() => {
  useFleetStore.setState({
    livePositions: {},
    alerts: [],
    channelStatus: 'disconnected',
  })
})

describe('fleetStore', () => {
  it('starts with empty positions and no alerts', () => {
    const state = useFleetStore.getState()
    expect(state.livePositions).toEqual({})
    expect(state.alerts).toHaveLength(0)
    expect(state.channelStatus).toBe('disconnected')
  })

  it('updateVehiclePosition stores live position by vehicle id', () => {
    const pos = {
      vehicle_id: 'v1',
      lat: 40.7128,
      lng: -74.006,
      heading: 90,
      speed_kmh: 45,
      timestamp: '2025-12-10T10:00:00Z',
    }

    act(() => {
      useFleetStore.getState().updateVehiclePosition(pos)
    })

    const state = useFleetStore.getState()
    expect(state.livePositions['v1']).toBeDefined()
    expect(state.livePositions['v1'].lat).toBe(40.7128)
    expect(state.livePositions['v1'].lng).toBe(-74.006)
  })

  it('updateVehiclePosition overwrites previous position', () => {
    act(() => {
      useFleetStore.getState().updateVehiclePosition({
        vehicle_id: 'v1', lat: 40.0, lng: -74.0, heading: 0, speed_kmh: 0, timestamp: 'T1',
      })
    })

    act(() => {
      useFleetStore.getState().updateVehiclePosition({
        vehicle_id: 'v1', lat: 40.8, lng: -74.1, heading: 45, speed_kmh: 60, timestamp: 'T2',
      })
    })

    expect(useFleetStore.getState().livePositions['v1'].lat).toBe(40.8)
  })

  it('addAlert adds to alert list capped at 50', () => {
    for (let i = 0; i < 55; i++) {
      act(() => {
        useFleetStore.getState().addAlert({
          id: `alert-${i}`,
          vehicle_id: 'v1',
          driver_id: 'd1',
          type: 'off_route',
          message: `Alert ${i}`,
          severity: 'warning',
          timestamp: new Date().toISOString(),
        })
      })
    }

    expect(useFleetStore.getState().alerts).toHaveLength(50)
  })

  it('dismissAlert removes alert by id', () => {
    act(() => {
      useFleetStore.getState().addAlert({
        id: 'a1',
        vehicle_id: 'v1',
        driver_id: 'd1',
        type: 'off_route',
        message: 'Off route',
        severity: 'warning',
        timestamp: new Date().toISOString(),
      })
    })

    act(() => {
      useFleetStore.getState().dismissAlert('a1')
    })

    expect(useFleetStore.getState().alerts).toHaveLength(0)
  })

  it('setChannelStatus updates connection status', () => {
    act(() => {
      useFleetStore.getState().setChannelStatus('connected')
    })

    expect(useFleetStore.getState().channelStatus).toBe('connected')
  })
})
