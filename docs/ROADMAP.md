# RouteMind — Product Roadmap

## Foundation Phase (Nov–Dec 2025) ✓ Complete

Core platform shipped:

- [x] Elixir/Phoenix backend with OTP supervision tree
- [x] VehicleProcess GenServer for per-vehicle real-time state
- [x] Phoenix Channel (WebSocket) for live dispatcher feed
- [x] GPS ingest pipeline with batch insert and Redis rate limiting
- [x] OR-Tools CVRPTW route optimizer (FastAPI service)
- [x] Oban job queue for async optimization and ETA recalculation
- [x] PostGIS KNN nearest-vehicle queries
- [x] Guardian JWT auth + device token system
- [x] React 18 + Vite + Mapbox GL frontend
- [x] Fleet map with live vehicle markers
- [x] Driver management with shift tracking
- [x] Analytics dashboard (KPI cards, performance chart, driver rankings)
- [x] Multi-stage production Dockerfiles + deployment automation
- [x] GitHub Actions CI (lint + test for all three services)

---

## Phase 2 — Intelligence Layer (Q1 2026)

### Route Optimization Improvements
- [ ] Real-time traffic integration (HERE Maps / Google Distance Matrix API fallback)
- [ ] Dynamic re-routing when vehicle is off-route for > 2 minutes
- [ ] Multi-day route planning with rest-stop constraints (HOS compliance)

### ETA Engine v2
- [ ] ML model replacing Haversine v1 (XGBoost trained on historical `gps_events`)
- [ ] Traffic-weighted travel time estimates
- [ ] Customer-facing ETA notifications (SMS via Twilio, email via Resend)

### Driver Experience
- [ ] Mobile-first driver app (React Native or PWA with offline support)
- [ ] Turn-by-turn navigation overlay on mobile
- [ ] Digital proof of delivery (photo upload + signature capture)

---

## Phase 3 — Scale & Integrations (Q2–Q3 2026)

### Fleet Integrations
- [ ] Telematics OBD-II device SDK (direct CAN bus data: fuel, RPM, fault codes)
- [ ] ELD (Electronic Logging Device) compliance module (FMCSA Hours of Service)
- [ ] TMS integration: Samsara, Verizon Connect webhooks
- [ ] SAP/Oracle ERP delivery order sync

### Infrastructure
- [ ] Multi-region active/passive Postgres with logical replication
- [ ] Elixir cluster (libcluster) for distributed VehicleProcess across nodes
- [ ] Kafka event bus for high-throughput GPS pipeline (replace direct DB inserts)
- [ ] Grafana + Prometheus observability stack

### Business
- [ ] Multi-tenant SaaS billing (Stripe, per-vehicle/per-month)
- [ ] Customer portal: live order tracking map (read-only WebSocket feed)
- [ ] Marketplace: third-party carrier dispatch
