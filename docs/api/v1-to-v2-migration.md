# API v1 → v2 Migration Guide

This guide covers breaking and non-breaking changes when migrating from
`/api/v1/` to `/api/v2/`.

## Timeline

| Milestone | Date |
|---|---|
| v2 released | 2026-05-05 |
| v1 enters maintenance (bug fixes only) | 2026-07-01 |
| v1 sunset (permanent redirect to v2) | 2027-01-01 |

## Breaking Changes

### 1. Pagination: offset → cursor

**v1** used `page` + `per_page` query parameters and returned an offset-based `meta`:

```json
// GET /api/v1/routes?page=2&per_page=25
{
  "data": [...],
  "meta": { "page": 2, "per_page": 25, "total": 143, "total_pages": 6 }
}
```

**v2** uses cursor-based pagination. This is stable under concurrent inserts
(a new route can't cause your page 2 to skip rows):

```json
// GET /api/v2/routes?limit=25
{
  "data": [...],
  "meta": { "limit": 25, "next_cursor": "Y3Vyc29yOjI1", "has_more": true }
}

// GET /api/v2/routes?limit=25&cursor=Y3Vyc29yOjI1
// ... next page
```

**Migration**: replace `page`/`per_page` loop with `cursor`/`has_more` loop:

```typescript
// Before (v1)
let page = 1
while (true) {
  const res = await client.get(`/api/v1/routes?page=${page}&per_page=50`)
  process(res.data.data)
  if (page >= res.data.meta.total_pages) break
  page++
}

// After (v2)
let cursor: string | null = null
while (true) {
  const params = cursor ? `limit=50&cursor=${cursor}` : 'limit=50'
  const res = await client.get(`/api/v2/routes?${params}`)
  process(res.data.data)
  if (!res.data.meta.has_more) break
  cursor = res.data.meta.next_cursor
}
```

### 2. Route `optimize` response shape

**v1** `/api/v1/routes/optimize` returned the optimized route synchronously
(could take up to 30 s for large stop counts, blocking the connection):

```json
{ "data": { "route": { ... }, "stops": [...] } }
```

**v2** `/api/v2/routes/optimize` immediately returns a job handle; poll for status:

```json
{
  "data": {
    "job_id": "01HZ8X...",
    "status": "queued",
    "estimated_duration_s": 30,
    "poll_url": "/api/v2/routes/optimize/01HZ8X.../status"
  }
}
```

Poll `/api/v2/routes/optimize/{job_id}/status` until `status` is `"completed"` or `"failed"`.
Typical p50 latency for 20–50 stops: 4–8 s.

### 3. Vehicle list: embedded location

**v1** required a separate call to `/api/v1/vehicles/{id}/location` to get current position.

**v2** embeds `current_location` directly in the list response:

```json
{
  "id": "...",
  "current_location": {
    "lat": 41.8781,
    "lng": -87.6298,
    "recorded_at": "2026-05-05T14:22:00Z"
  }
}
```

`current_location` is `null` if no GPS event has been received for the vehicle.

### 4. Removed endpoints in v2

The following v1 endpoints are **not present** in v2 (use alternatives):

| v1 endpoint | Alternative |
|---|---|
| `GET /api/v1/vehicles/{id}/location` | `current_location` field in `GET /api/v2/vehicles/{id}` |
| `GET /api/v1/vehicles/{id}/track` | WebSocket channel `vehicle:{id}` |

## Non-Breaking Changes (additions in v2)

- Route objects include `stops_count` and `distance_m` in list responses.
- `/api/v2/routes/optimize` accepts a `constraints` object with `time_windows`,
  `max_duration_s`, and `max_distance_m`.
- Vehicle objects include `telematics` (speed, heading, fuel) in detail responses.
- All timestamps are `date-time` ISO 8601 strings with timezone (`Z` or offset).

## Authentication

No changes. Bearer tokens and API keys issued for v1 work unchanged with v2.

## SDK Updates

The official TypeScript SDK (`@routemind/sdk`) v2.0 targets `/api/v2` by default.
Pass `apiVersion: 'v1'` to the constructor for backward compatibility during migration.

## Support

Questions? Email api-support@routemind.io or open a ticket in the customer portal.
