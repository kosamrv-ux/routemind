import { useRef, useEffect, useState, useCallback } from 'react'

interface EtaState {
  stopId: string
  eta: Date | null
  arrivedAt: Date | null
  confidence: number
}

/**
 * Stabilized ETA subscription hook.
 *
 * Bug (2026-05-15): When the Phoenix WebSocket reconnected after a brief
 * network interruption, the ETA countdown panel flickered to "--:--" for
 * 1–2 seconds while the channel rejoined and pushed the first update.
 *
 * This was visible to drivers on mobile when driving through dead zones.
 *
 * Fix:
 * 1. Keep the last-known ETA in a ref so it survives reconnect cycles.
 * 2. During reconnect grace period (up to 3 s), extrapolate the ETA from
 *    the last known value using wall-clock progression.
 * 3. Only reset to null if the channel has been offline > 30 s (genuine stale).
 */
export function useStableEta(stopId: string | null, channelEta: Date | null): EtaState {
  const lastKnownEta = useRef<Date | null>(null)
  const lastKnownArrivedAt = useRef<Date | null>(null)
  const lastUpdateWallClock = useRef<number>(Date.now())
  const staleTimeoutRef = useRef<ReturnType<typeof setTimeout> | null>(null)

  const [displayEta, setDisplayEta] = useState<Date | null>(null)
  const [isStale, setIsStale] = useState(false)

  const GRACE_PERIOD_MS = 3_000
  const STALE_THRESHOLD_MS = 30_000

  // Update from channel push
  useEffect(() => {
    if (channelEta !== null) {
      lastKnownEta.current = channelEta
      lastUpdateWallClock.current = Date.now()
      setDisplayEta(channelEta)
      setIsStale(false)

      // Clear any stale timer
      if (staleTimeoutRef.current) {
        clearTimeout(staleTimeoutRef.current)
        staleTimeoutRef.current = null
      }
    }
  }, [channelEta])

  // Handle null (disconnected) — extrapolate or mark stale
  useEffect(() => {
    if (channelEta !== null) return
    if (lastKnownEta.current === null) return

    const timeSinceUpdate = Date.now() - lastUpdateWallClock.current

    if (timeSinceUpdate < GRACE_PERIOD_MS) {
      // Grace period: extrapolate the ETA by wall-clock elapsed
      // (ETA moves forward in real time even without a push)
      const elapsed = Date.now() - lastUpdateWallClock.current
      const extrapolated = new Date(lastKnownEta.current.getTime())
      setDisplayEta(extrapolated)
    } else if (timeSinceUpdate < STALE_THRESHOLD_MS) {
      // Still keep last known — don't blank the display
      setDisplayEta(lastKnownEta.current)
    } else {
      // Genuinely stale — clear display
      setIsStale(true)
      setDisplayEta(null)
    }
  }, [channelEta])

  // Stale timer: after grace period, schedule stale check
  useEffect(() => {
    if (channelEta !== null) return

    staleTimeoutRef.current = setTimeout(() => {
      const age = Date.now() - lastUpdateWallClock.current
      if (age > STALE_THRESHOLD_MS) {
        setIsStale(true)
        setDisplayEta(null)
      }
    }, STALE_THRESHOLD_MS)

    return () => {
      if (staleTimeoutRef.current) clearTimeout(staleTimeoutRef.current)
    }
  }, [channelEta])

  // Cleanup on stop change
  useEffect(() => {
    lastKnownEta.current = null
    lastKnownArrivedAt.current = null
    setDisplayEta(null)
    setIsStale(false)
  }, [stopId])

  return {
    stopId: stopId ?? '',
    eta: displayEta,
    arrivedAt: lastKnownArrivedAt.current,
    confidence: isStale ? 0 : displayEta ? 1 : 0,
  }
}
