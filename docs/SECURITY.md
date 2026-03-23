# Routemind Security Controls

This document describes the security controls implemented in the Routemind platform
as part of the March–April 2026 Security Hardening phase.

---

## Table of Contents

1. [Authentication and Authorization](#1-authentication-and-authorization)
2. [Rate Limiting](#2-rate-limiting)
3. [Input Validation](#3-input-validation)
4. [CORS Configuration](#4-cors-configuration)
5. [Security Headers](#5-security-headers)
6. [Secrets Management](#6-secrets-management)
7. [Audit Logging](#7-audit-logging)
8. [Transport Security](#8-transport-security)
9. [Dependency Security](#9-dependency-security)
10. [Incident Response](#10-incident-response)

---

## 1. Authentication and Authorization

**Technology:** Guardian JWT (HS512) + Guardian.DB for server-side token revocation.

**Token lifetime:**
- Access token: 1 hour
- Refresh token: 30 days (stored in `guardian_tokens` table, revocable)

**Authorization model:**
- Role-based: `admin`, `dispatcher`, `driver`, `viewer`
- Fleet-scoped: every resource is filtered by `fleet_id` derived from the JWT claim
- `RequireRole` plug enforces role minimums per endpoint group

**Session security:**
- Tokens are Bearer tokens in the Authorization header (not cookies)
- Refresh token rotation: each refresh invalidates the previous refresh token
- Token revocation on logout stored in `guardian_tokens` table

---

## 2. Rate Limiting

All limits apply per 60-second sliding window, enforced via atomic Redis Lua script.

| Bucket               | Limit          | Key                        | Action on exceed |
|----------------------|----------------|----------------------------|------------------|
| GPS ingest           | 1 000 req/min  | Per device token           | HTTP 429         |
| Route optimization   | 10 req/min     | Per fleet_id               | HTTP 429         |
| General API          | 300 req/min    | Per authenticated user_id  | HTTP 429         |
| Auth login (by IP)   | 10 req/min     | Per IP address             | HTTP 429         |
| Auth login (by cred) | 5 req/min      | Per IP + email hash        | HTTP 429         |

On Redis unavailability: fail-open (requests pass through) to prevent Redis
outage from taking down the API. Alert fires within 2 minutes via CloudWatch.

Response headers: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`,
`Retry-After` (on 429 only).

---

## 3. Input Validation

`Routemind.Auth.InputValidator` validates all API inputs before they reach Ecto:

- **UUID format:** v4 regex on all entity ID parameters (blocks ID enumeration probes)
- **Geographic bounds:** lat -90..90, lon -180..180
- **String lengths:** names ≤ 255, addresses ≤ 500, notes ≤ 2 000 chars
- **Null byte rejection:** prevents filesystem path injection in string fields
- **Date format:** ISO 8601 enforced for filter parameters

Additionally, `PreventSQLInjection` plug scans for SQLi patterns before request
processing. This is defence-in-depth (Ecto parameterized queries prevent actual
injection). Pattern detections are logged as `suspicious_activity_detected` events.

---

## 4. CORS Configuration

The `CORS` plug enforces an explicit origin allowlist — no wildcard origins.

| Environment | Allowed Origins                                                   |
|-------------|-------------------------------------------------------------------|
| development | `http://localhost:5173`, `http://localhost:4000`                  |
| staging     | `https://app-staging.routemind.io`, `https://admin-staging...`   |
| production  | `https://app.routemind.io`, `https://admin.routemind.io`, ...    |

Production origins are configured via the `CORS_ALLOWED_ORIGINS` environment variable
(comma-separated). The variable is injected from AWS Secrets Manager at container start.

Unlisted origins receive HTTP 403 (not a reflected Origin header back).

---

## 5. Security Headers

All API responses include:

| Header                    | Value                                                    |
|---------------------------|----------------------------------------------------------|
| Content-Security-Policy   | `default-src 'none'; connect-src 'self'; frame-ancestors 'none'` |
| Strict-Transport-Security | `max-age=31536000; includeSubDomains`                    |
| X-Content-Type-Options    | `nosniff`                                                |
| X-Frame-Options           | `DENY`                                                   |
| X-XSS-Protection          | `0` (CSP supersedes; legacy filter disabled)             |
| Referrer-Policy           | `strict-origin-when-cross-origin`                        |
| Permissions-Policy        | Deny geolocation, camera, microphone, payment, usb       |
| Cache-Control             | `no-store, max-age=0`                                    |

---

## 6. Secrets Management

All production secrets are stored in AWS Secrets Manager (KMS-encrypted).
No secrets are stored in environment files, code, or Docker images.

**Secrets inventory:**

| Secret                             | Purpose                          | Rotation     |
|------------------------------------|----------------------------------|--------------|
| `guardian-secret`                  | JWT signing key (HS512)          | 90 days      |
| `db/connection-string`             | RDS PostgreSQL URL               | Managed (RDS)|
| `redis-url`                        | ElastiCache connection string    | On breach    |
| `webhook-signing-secret`           | HMAC-SHA256 for webhooks         | 90 days      |
| `sentry-dsn`                       | Error reporting DSN              | Annual       |
| `mapbox-api-key`                   | Tile server API key              | Annual       |

**Rotation procedure (Guardian secret — 90 days):**

1. Generate new secret: `openssl rand -hex 64`
2. Update Secrets Manager: `aws secretsmanager put-secret-value --secret-id routemind-production/guardian-secret --secret-string <new>`
3. ECS tasks pick up new secret on next deploy (rolling, zero-downtime)
4. All existing access tokens remain valid until expiry (1 hour)
5. Refresh tokens issued with the old key become invalid on first use — users re-login
6. Notify support team to expect increased login volume for ~30 days

**Webhook signing rotation (zero-downtime):**

See `.env.example` § Webhooks for the dual-accept window procedure.

---

## 7. Audit Logging

`Routemind.Auth.AuditLogger` records sensitive operations to two destinations:

1. **Structured Logger** — JSON format, shipped via CloudWatch Logs Insights
   to S3 for long-term storage (7-year retention for SOC 2 Type II)
2. **PostgreSQL `audit_logs` table** — queryable via admin panel, 90-day retention

**Audited events:**
- `login_success`, `login_failure`
- `permission_denied`
- `user_created`, `user_deactivated`, `role_changed`
- `route_dispatched`, `route_cancelled`
- `fleet_settings_updated`
- `analytics_export_requested`
- `impersonation_started`, `impersonation_ended`
- `suspicious_activity_detected` (SQLi probes, rate limit triggers)

Sensitive events log at `:warning` level. CloudWatch metric filters alert
on sustained `login_failure` or `permission_denied` spikes (> 10 in 5 minutes).

---

## 8. Transport Security

- **TLS 1.2+** enforced at ALB level (TLS 1.0/1.1 disabled via security policy)
- **HSTS** preloaded at 1-year max-age with `includeSubDomains`
- **Certificate management:** AWS Certificate Manager (auto-renewed)
- **Internal traffic:** VPC-internal communication uses HTTPS between services

---

## 9. Dependency Security

- **ECR scan-on-push:** Docker images scanned for CVEs on each push
- **Elixir dependencies:** `mix hex.audit` runs in CI
- **Python dependencies:** `pip-audit` runs in CI (optimizer service)
- **Node dependencies:** `npm audit --audit-level=high` runs in CI
- **Automated PRs:** Dependabot configured for all package ecosystems

---

## 10. Incident Response

**Detection → Escalation → Resolution:**

| Severity | Detection              | Escalation                    | SLA             |
|----------|------------------------|-------------------------------|-----------------|
| P1       | PagerDuty (immediate)  | On-call + Head of Platform    | Acknowledge 15m |
| P2       | PagerDuty              | On-call                       | Acknowledge 30m |
| P3       | Slack #security-alerts | Platform team (business hours)| 4 hours         |

**Active breach response:**
1. Immediately revoke suspected compromised tokens: `Routemind.Auth.TokenStore.revoke_all_for_user/1`
2. Rotate the affected secret (see § 6)
3. Review `audit_logs` for the suspected actor over the last 30 days
4. Notify affected fleet administrators
5. File incident report within 24 hours (internal wiki)

**Contact:** security@routemind.io (encrypted via PGP key in keybase.io/routemind)
