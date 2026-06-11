# Release Notes

## v1.0.0 — 2026-06-14 (General Availability)

We're excited to announce the general availability of Routemind v1.0.0, the
first production-ready release of our logistics route optimization and fleet
tracking platform.

### Highlights

**Enterprise multi-tenancy**
Full organization/workspace isolation with row-level org_id scoping on all
resources, enforced by the OrgScope plug and TenantQuery helpers.  Each
enterprise organization is fully isolated at the application layer with
PostgreSQL RLS as a defence-in-depth layer on sensitive tables.

**API v2 with cursor pagination**
The new `/api/v2/` endpoints feature cursor-based pagination (stable under
concurrent inserts), embedded vehicle location in list responses, and async
route optimization with a job status poll endpoint.  v1 remains supported
with a sunset date of 2027-01-01.

**SSO (Enterprise plan)**
Okta OIDC and Google Workspace OIDC are supported.  SAML integration is
planned for Q3 2026.

**Webhook delivery**
Subscribe to 13 event types (route, vehicle, driver, stop, geofence) at any
HTTPS endpoint.  Deliveries are HMAC-SHA256 signed, retried up to 5 times,
and auto-disabled after sustained failure.

**API key management**
Create machine-to-machine API keys with fine-grained scope control, rotation,
and revocation.  Keys use a `rmk_live_` prefix for automatic detection by
secret scanners.

**HERE Maps integration**
Address geocoding, traffic-aware travel-time matrix, and traffic flow data
now power the route optimizer, replacing the static distance estimation used
in beta.

**Audit log viewer**
Enterprise admins can view and export the complete audit log with filtering
by action type, user, and time range.

### Performance

- Route list query p99 improved 73% via covering indexes from load testing
- HERE Maps distance matrix cached in Redis (6 h TTL): 9.4 s → 0.06 s warm
- Oban per-queue concurrency tuned from 50-org load test
- Mapbox GL cluster source replaces DOM-marker-per-vehicle (200-vehicle mobile)

### Bug Fixes

- Timezone normalization for ETA time-window constraints (fixes 6–7 h drift
  for US Central/Mountain fleets)
- GPS batch deduplication for Teltonika FMB140 reconnect burst
- UTF-8 sanitization for CP1252-encoded address imports
- OR-Tools infeasible solution now returns actionable conflicting stop list
- Stop batch update scoped by org_id (closes potential cross-tenant access)

### Upgrade Notes

This is the first production release; no upgrade path from beta is required.
Run `mix ecto.migrate` on fresh deployments.  All migrations are idempotent.

### Known Issues

- SSO: SAML support deferred to v1.1.0 (Q3 2026)
- Mobile app: not yet available; driver interface is web-only
- Analytics: the heatmap endpoint returns synthetic data in v1.0.0;
  real PostGIS density computation ships in v1.1.0

### API Compatibility

- `/api/v1/` — supported, bug fixes only, sunset 2027-01-01
- `/api/v2/` — current, all new features

See [docs/api/v1-to-v2-migration.md](api/v1-to-v2-migration.md) for the migration guide.
