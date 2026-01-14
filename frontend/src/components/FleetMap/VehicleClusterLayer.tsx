import React, { useEffect, useRef } from 'react'
import mapboxgl from 'mapbox-gl'
import type { VehicleLocation } from '../../types'

interface VehicleClusterLayerProps {
  map: mapboxgl.Map | null
  vehicles: VehicleLocation[]
  onVehicleClick?: (vehicleId: string) => void
}

const SOURCE_ID = 'fleet-vehicles'
const CLUSTER_LAYER_ID = 'vehicle-clusters'
const CLUSTER_COUNT_LAYER_ID = 'vehicle-cluster-count'
const UNCLUSTERED_LAYER_ID = 'vehicle-unclustered'

/**
 * Adds a GeoJSON source with supercluster-based clustering for fleet vehicles.
 * Clusters collapse at zoom < 14; individual vehicle markers appear at zoom >= 14.
 *
 * Color coding:
 *   green  — in_progress (on route)
 *   blue   — dispatched (en route to start)
 *   gray   — idle / available
 *   red    — alert / HOS violation
 */
export default function VehicleClusterLayer({
  map,
  vehicles,
  onVehicleClick,
}: VehicleClusterLayerProps) {
  const clickHandlerRef = useRef<((e: mapboxgl.MapMouseEvent) => void) | null>(null)

  useEffect(() => {
    if (!map) return

    const geojson: GeoJSON.FeatureCollection = {
      type: 'FeatureCollection',
      features: vehicles.map((v) => ({
        type: 'Feature',
        geometry: { type: 'Point', coordinates: [v.lng, v.lat] },
        properties: {
          vehicleId: v.vehicle_id,
          status: v.status,
          licensePlate: v.license_plate,
          driverName: v.driver_name ?? '',
          speedKmh: v.speed_kmh ?? 0,
        },
      })),
    }

    // Add or update source
    if (map.getSource(SOURCE_ID)) {
      ;(map.getSource(SOURCE_ID) as mapboxgl.GeoJSONSource).setData(geojson)
      return
    }

    map.addSource(SOURCE_ID, {
      type: 'geojson',
      data: geojson,
      cluster: true,
      clusterMaxZoom: 13,
      clusterRadius: 50,
    })

    // Cluster circles
    map.addLayer({
      id: CLUSTER_LAYER_ID,
      type: 'circle',
      source: SOURCE_ID,
      filter: ['has', 'point_count'],
      paint: {
        'circle-color': ['step', ['get', 'point_count'], '#4F46E5', 10, '#7C3AED', 30, '#DC2626'],
        'circle-radius': ['step', ['get', 'point_count'], 20, 10, 30, 30, 40],
        'circle-opacity': 0.85,
      },
    })

    // Cluster count labels
    map.addLayer({
      id: CLUSTER_COUNT_LAYER_ID,
      type: 'symbol',
      source: SOURCE_ID,
      filter: ['has', 'point_count'],
      layout: {
        'text-field': '{point_count_abbreviated}',
        'text-font': ['DIN Offc Pro Medium', 'Arial Unicode MS Bold'],
        'text-size': 14,
      },
      paint: { 'text-color': '#ffffff' },
    })

    // Individual vehicle markers
    map.addLayer({
      id: UNCLUSTERED_LAYER_ID,
      type: 'circle',
      source: SOURCE_ID,
      filter: ['!', ['has', 'point_count']],
      paint: {
        'circle-color': [
          'match',
          ['get', 'status'],
          'in_progress',
          '#10B981',
          'dispatched',
          '#3B82F6',
          'idle',
          '#6B7280',
          '#EF4444',
        ],
        'circle-radius': 10,
        'circle-stroke-width': 2,
        'circle-stroke-color': '#ffffff',
      },
    })

    // Click handler for individual vehicles
    const clickHandler = (e: mapboxgl.MapMouseEvent) => {
      const features = map.queryRenderedFeatures(e.point, {
        layers: [UNCLUSTERED_LAYER_ID],
      })

      if (features.length > 0 && features[0].properties) {
        const vehicleId = features[0].properties.vehicleId as string
        onVehicleClick?.(vehicleId)

        new mapboxgl.Popup({ offset: 15 })
          .setLngLat((features[0].geometry as GeoJSON.Point).coordinates as [number, number])
          .setHTML(
            `<div class="text-sm font-semibold">${features[0].properties.licensePlate}</div>
             <div class="text-xs text-gray-500">${features[0].properties.driverName}</div>
             <div class="text-xs mt-1">${features[0].properties.speedKmh} km/h</div>`
          )
          .addTo(map)
      }
    }

    clickHandlerRef.current = clickHandler
    map.on('click', UNCLUSTERED_LAYER_ID, clickHandler)
    map.on('mouseenter', UNCLUSTERED_LAYER_ID, () => {
      map.getCanvas().style.cursor = 'pointer'
    })
    map.on('mouseleave', UNCLUSTERED_LAYER_ID, () => {
      map.getCanvas().style.cursor = ''
    })

    return () => {
      if (clickHandlerRef.current) {
        map.off('click', UNCLUSTERED_LAYER_ID, clickHandlerRef.current)
      }
      for (const id of [CLUSTER_LAYER_ID, CLUSTER_COUNT_LAYER_ID, UNCLUSTERED_LAYER_ID]) {
        if (map.getLayer(id)) map.removeLayer(id)
      }
      if (map.getSource(SOURCE_ID)) map.removeSource(SOURCE_ID)
    }
  }, [map, vehicles, onVehicleClick])

  return null
}
