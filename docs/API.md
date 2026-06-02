# Routemind API Reference

This document is the human-readable complement to the machine-readable
[OpenAPI 3.1 spec](api/openapi.yaml).

## Base URLs

| Environment | URL |
|---|---|
| Production | `https://api.routemind.io` |
| Staging | `https://staging-api.routemind.io` |
| Local dev | `http://localhost:4000` |

## Authentication

### JWT Bearer token (user sessions)

```bash
# 1. Login
curl -X POST https://api.routemind.io/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"you@example.com","password":"••••••••"}'

# Response: { "data": { "token": "eyJ...", "token_type": "Bearer", "expires_in": 86400 } }

# 2. Use the token
curl https://api.routemind.io/api/v2/routes \
  -H "Authorization: Bearer eyJ..."
```

JWT tokens expire in 24 hours.  Refresh with `POST /api/v1/auth/refresh`.

### API keys (machine-to-machine)

```bash
curl https://api.routemind.io/api/v2/routes \
  -H "X-API-Key: rmk_live_..."
```

API keys are created in the dashboard under **Settings → API Keys** or via
`POST /api/v1/api-keys`.  The plaintext key is shown exactly once at creation.

### SSO (enterprise)

```bash
# 1. Get the redirect URL for your organization
curl "https://api.routemind.io/api/v1/auth/sso/authorize?org_slug=acme-logistics"
# Response: { "data": { "redirect_url": "https://acme.okta.com/oauth2/..." } }

# 2. After login, the IdP redirects to our callback; we return a token
# GET /api/v1/auth/sso/callback?code=...&state=... → { "data": { "token": "..." } }
```

---

## Rate Limits

| Plan | Requests/min |
|---|---|
| Starter | 120 |
| Growth | 600 |
| Enterprise | 3 000 |

Rate limit headers on every response:
```
RateLimit-Limit: 600
RateLimit-Remaining: 598
RateLimit-Reset: 47
```

On `429 Too Many Requests`, the `Retry-After` header contains seconds to wait.

---

## Routes API

### List routes (v2)

```
GET /api/v2/routes
```

| Parameter | Type | Default | Description |
|---|---|---|---|
| `limit` | integer | 25 | Results per page (max 100) |
| `cursor` | string | — | Cursor from previous response |
| `status` | string | — | Filter by status |

**Status values**: `pending`, `dispatched`, `in_progress`, `completed`, `failed`, `archived`

**Response**:
```json
{
  "data": [
    {
      "id": "01HZ8X...",
      "name": "Chicago AM Run",
      "status": "in_progress",
      "org_id": "...",
      "fleet_id": "...",
      "driver_id": "...",
      "vehicle_id": "...",
      "distance_m": 48200,
      "duration_s": 5400,
      "stops_count": 12,
      "scheduled_at": "2026-06-02T08:00:00Z",
      "started_at": "2026-06-02T08:05:00Z",
      "completed_at": null,
      "inserted_at": "2026-06-01T14:30:00Z",
      "updated_at": "2026-06-02T08:05:00Z"
    }
  ],
  "meta": {
    "limit": 25,
    "next_cursor": "Y3Vyc29yOjI1",
    "has_more": true
  }
}
```

### Create route

```
POST /api/v2/routes
Content-Type: application/json

{
  "route": {
    "name": "Chicago PM Run",
    "fleet_id": "...",
    "driver_id": "...",
    "vehicle_id": "...",
    "scheduled_at": "2026-06-02T14:00:00Z"
  }
}
```

### Optimize route (async)

```
POST /api/v2/routes/optimize
Content-Type: application/json

{
  "route": {
    "fleet_id": "...",
    "stop_ids": ["stop-1", "stop-2", "..."],
    "vehicle_id": "...",
    "constraints": {
      "max_duration_s": 28800,
      "time_windows": [
        {
          "stop_id": "stop-1",
          "earliest": "2026-06-02T09:00:00-05:00",
          "latest": "2026-06-02T11:00:00-05:00"
        }
      ]
    }
  }
}
```

Response (202 Accepted):
```json
{
  "data": {
    "job_id": "01HZ8X...",
    "status": "queued",
    "estimated_duration_s": 8,
    "poll_url": "/api/v2/routes/optimize/01HZ8X.../status"
  }
}
```

Poll the `poll_url` until `status` is `"completed"` or `"failed"`.
Typical latency: 4–8 s for 20–50 stops.

---

## Vehicles API

### List vehicles (v2)

```
GET /api/v2/vehicles?limit=25&status=active
```

Each vehicle includes `current_location` embedded (no separate call needed):

```json
{
  "data": [
    {
      "id": "...",
      "name": "Truck 12",
      "license_plate": "IL-8473Z",
      "vehicle_type": "box_truck",
      "status": "active",
      "current_location": {
        "lat": 41.8781,
        "lng": -87.6298,
        "recorded_at": "2026-06-02T09:22:00Z"
      }
    }
  ]
}
```

---

## Analytics API

### Fleet summary

```
GET /api/v1/analytics/fleet-summary
```

Response:
```json
{
  "data": {
    "active_vehicles": 18,
    "active_drivers": 15,
    "routes_today": 24,
    "completed_today": 18,
    "on_time_pct": 87.5,
    "avg_route_duration_s": 12600
  }
}
```

---

## Webhooks API

### Subscribe to events

```
POST /api/v1/webhooks
Content-Type: application/json

{
  "webhook": {
    "url": "https://your-service.example.com/routemind-events",
    "events": ["route.completed", "stop.failed"],
    "description": "Slack alert channel"
  }
}
```

### Verifying webhook signatures

Every delivery includes:
```
X-Routemind-Signature: sha256=<hex>
X-Routemind-Timestamp: 1748870400
```

Verify in Python:
```python
import hmac, hashlib

def verify(secret: str, payload: bytes, sig_header: str, timestamp: str) -> bool:
    signed = f"{timestamp}.{payload.decode()}"
    expected = hmac.new(secret.encode(), signed.encode(), hashlib.sha256).hexdigest()
    _, received = sig_header.split("=", 1)
    return hmac.compare_digest(expected, received)
```

### Event payload format

```json
{
  "id": "evt_01HZ...",
  "event": "route.completed",
  "created_at": "2026-06-02T09:45:00Z",
  "data": {
    "route_id": "...",
    "status": "completed",
    "driver_id": "...",
    "stops_completed": 12,
    "stops_total": 12
  }
}
```

---

## API Keys API

### Create API key

```
POST /api/v1/api-keys
Content-Type: application/json

{
  "api_key": {
    "name": "CI/CD Pipeline",
    "scopes": ["routes:read", "vehicles:read"],
    "expires_at": "2027-06-01T00:00:00Z"
  }
}
```

Response (201 Created — plaintext key shown once):
```json
{
  "data": {
    "id": "...",
    "name": "CI/CD Pipeline",
    "key_prefix": "rmk_live_Qk9GS3",
    "plaintext_key": "rmk_live_Qk9GS3Zh...",
    "scopes": ["routes:read", "vehicles:read"]
  }
}
```

### Rotate API key

```
POST /api/v1/api-keys/{id}/rotate
```

Returns a new key with the same name and scopes.  The old key is immediately revoked.

---

## Audit Log API

Available on Enterprise plan only.

```
GET /api/v1/audit-logs?page=1&per_page=50&action=route.dispatched
```

| Parameter | Description |
|---|---|
| `action` | Filter by action type |
| `user_id` | Filter by actor |
| `after` | ISO 8601 datetime lower bound |
| `before` | ISO 8601 datetime upper bound |

Export as CSV:
```
GET /api/v1/audit-logs/export
```

---

## Error Responses

All errors follow a consistent shape:

```json
{ "error": "human-readable message", "code": "machine_readable_code" }
```

| HTTP status | `code` example | When |
|---|---|---|
| 400 | `json_decode_error` | Malformed request body |
| 401 | `unauthorized` | Missing or expired token |
| 403 | `forbidden` | Insufficient permissions |
| 404 | `not_found` | Resource doesn't exist or wrong org |
| 409 | `unique_constraint_violation` | Duplicate resource |
| 422 | `validation_error` | Invalid field values |
| 429 | `rate_limited` | Too many requests |
| 503 | `db_pool_exhausted` | Transient — retry after `Retry-After` seconds |

Validation errors include field-level details:
```json
{
  "errors": {
    "url": ["must be a valid HTTP/HTTPS URL"],
    "events": ["must subscribe to 1–20 events"]
  }
}
```
