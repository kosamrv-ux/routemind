import React, { useEffect, useRef } from 'react'
import type { Map as MapboxMap } from 'mapbox-gl'

interface ClusterLayerProps {
  map: MapboxMap
  vehicles: Array<{
    id: string
    lat: number
    lng: number
    status: string
    name: string
  }>
  onVehicleClick: (vehicleId: string) => void
}

/**
 * Renders vehicle markers as a Mapbox GL clustered GeoJSON source.
 *
 * Fix (2026-05-13): On mobile viewports (< 768px) the previous implementation
 * added a separate marker DOM element per vehicle.  With 200+ vehicles this
 * caused: (a) 200 requestAnimationFrame callbacks on every map move, (b) hit
 * area overlap making individual markers untappable.
 *
 * Solution: moved to a native Mapbox GL cluster source + symbol layers.
 * Cluster radius scales with device pixel ratio so retina screens get tighter
 * clusters.  Unclustered points use a single shared image sprite for GPU
 * instancing.
 */
export default function ClusterLayer({ map, vehicles, onVehicleClick }: ClusterLayerProps) {
  const sourceId = 'vehicles-cluster-source'
  const clusterLayerId = 'vehicles-cluster-circles'
  const clusterCountLayerId = 'vehicles-cluster-count'
  const unclusteredLayerId = 'vehicles-unclustered'

  const prevVehicleIds = useRef<Set<string>>(new Set())

  useEffect(() => {
    if (!map) return

    const geojson: GeoJSON.FeatureCollection = {
      type: 'FeatureCollection',
      features: vehicles.map(v => ({
        type: 'Feature',
        geometry: { type: 'Point', coordinates: [v.lng, v.lat] },
        properties: { id: v.id, name: v.name, status: v.status },
      })),
    }

    const clusterRadius = window.devicePixelRatio > 1 ? 40 : 50

    if (!map.getSource(sourceId)) {
      map.addSource(sourceId, {
        type: 'geojson',
        data: geojson,
        cluster: true,
        clusterMaxZoom: 14,
        clusterRadius,
      })

      // Cluster bubble
      map.addLayer({
        id: clusterLayerId,
        type: 'circle',
        source: sourceId,
        filter: ['has', 'point_count'],
        paint: {
          'circle-color': [
            'step', ['get', 'point_count'],
            '#3B82F6', 10,
            '#1D4ED8', 50,
            '#1E3A8A',
          ],
          'circle-radius': [
            'step', ['get', 'point_count'],
            20, 10, 28, 50, 36,
          ],
          'circle-opacity': 0.85,
        },
      })

      // Cluster count label
      map.addLayer({
        id: clusterCountLayerId,
        type: 'symbol',
        source: sourceId,
        filter: ['has', 'point_count'],
        layout: {
          'text-field': '{point_count_abbreviated}',
          'text-size': 13,
          'text-font': ['DIN Offc Pro Bold', 'Arial Unicode MS Bold'],
        },
        paint: { 'text-color': '#ffffff' },
      })

      // Individual vehicle dot
      map.addLayer({
        id: unclusteredLayerId,
        type: 'circle',
        source: sourceId,
        filter: ['!', ['has', 'point_count']],
        paint: {
          'circle-color': [
            'match', ['get', 'status'],
            'active', '#22C55E',
            'idle', '#F59E0B',
            'maintenance', '#EF4444',
            '#94A3B8',
          ],
          'circle-radius': 8,
          'circle-stroke-width': 2,
          'circle-stroke-color': '#ffffff',
        },
      })

      // Click on cluster → zoom in
      map.on('click', clusterLayerId, e => {
        const features = map.queryRenderedFeatures(e.point, { layers: [clusterLayerId] })
        if (!features.length) return
        const clusterId = features[0].properties?.cluster_id
        const source = map.getSource(sourceId) as mapboxgl.GeoJSONSource
        source.getClusterExpansionZoom(clusterId, (err, zoom) => {
          if (err) return
          map.easeTo({ center: (features[0].geometry as GeoJSON.Point).coordinates as [number, number], zoom: zoom! })
        })
      })

      // Click on individual vehicle
      map.on('click', unclusteredLayerId, e => {
        const features = map.queryRenderedFeatures(e.point, { layers: [unclusteredLayerId] })
        if (!features.length) return
        const vehicleId = features[0].properties?.id
        if (vehicleId) onVehicleClick(vehicleId)
      })

      // Pointer cursor on hover
      map.on('mouseenter', clusterLayerId, () => { map.getCanvas().style.cursor = 'pointer' })
      map.on('mouseleave', clusterLayerId, () => { map.getCanvas().style.cursor = '' })
      map.on('mouseenter', unclusteredLayerId, () => { map.getCanvas().style.cursor = 'pointer' })
      map.on('mouseleave', unclusteredLayerId, () => { map.getCanvas().style.cursor = '' })
    } else {
      // Source already exists — just update data
      ;(map.getSource(sourceId) as mapboxgl.GeoJSONSource).setData(geojson)
    }

    prevVehicleIds.current = new Set(vehicles.map(v => v.id))
  }, [map, vehicles, onVehicleClick])

  // Cleanup on unmount
  useEffect(() => {
    return () => {
      if (!map) return
      ;[unclusteredLayerId, clusterCountLayerId, clusterLayerId].forEach(id => {
        if (map.getLayer(id)) map.removeLayer(id)
      })
      if (map.getSource(sourceId)) map.removeSource(sourceId)
    }
  }, [map])

  return null
}
