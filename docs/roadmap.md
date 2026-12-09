# PulseCheck - Implementation Roadmap

**Status:** Stages 0-4 complete (local MVP). Post-MVP hardening/polish remains.
**Reference:** `docs/architecture.md` is the contract for behavior and API shape.

Slices were ordered so each one is demonstrable on its own.

---

## Stage 0 - Workspace & architecture (complete)

- [x] Directory tree: `mobile/`, `backend/`, `database/`, `docs/`
- [x] `docs/architecture.md` (system, schema, API, security, monitoring, networking)
- [x] `.env.example`, `.gitignore`, `docker-compose.yml`
- [x] Git repository initialized and pushed to `github.com/AAKING333/PulseCheck`

**Exit criteria:** a new developer can read the architecture doc and explain how a check travels from scheduler to Postgres to the app. Met.

---

## Stage 1 - Backend API & Database Foundation (complete)

**Goal:** running, tested Flask API on PostgreSQL with accounts and target CRUD + ownership isolation.

Delivered:
- [x] Flask app factory/config/extensions, health endpoint
- [x] SQLAlchemy models + Alembic baseline/migrations
- [x] Auth (register/login/me), bcrypt password hashing, JWT auth guard
- [x] Targets CRUD with ownership checks and validation
- [x] Consistent JSON error/success envelopes
- [x] Backend tests and local Docker workflow

---

## Stage 2 - Monitoring Engine (complete)

**Goal:** enabled targets are checked and results are visible through the API.

Delivered:
- [x] Monitoring checker service (bounded HTTP checks, outcome classification)
- [x] APScheduler single-process scheduling + job sync
- [x] `check_results` persistence and manual check trigger endpoint
- [x] Incident open/resolve lifecycle
- [x] Target metrics / checks / incidents endpoints
- [x] E2E smoke coverage (`backend/tests/test_stage2_e2e.py`)

---

## Stage 3 - Flutter Client (complete)

**Goal:** Android client works against the real backend for core monitoring flows.

Delivered:
- [x] Flutter app scaffold/config (`API_BASE_URL` dart-define support)
- [x] API client + secure token storage + auth session restore
- [x] Login/register UI and auth flow
- [x] Target list UI (loading/empty/error states, status counts, CRUD actions, manual check, pause/resume)
- [x] Target detail UI (24h/7d/30d uptime, incidents timeline, recent checks history)
- [x] Navigation wiring and dark UI aligned to `docs/DESIGN.md`

---

## Stage 4 - QA, packaging & documentation finalization (complete)

**Goal:** verify the MVP on emulator, package an APK, and make docs truthful.

Delivered:
- [x] Docker backend health verified locally
- [x] Realistic QA data seeded (healthy, failing/open-incident, paused targets)
- [x] Emulator QA pass and screenshots captured (`docs/qa_screenshots/`)
- [x] Visual QA inspection + small UI overflow fixes (header truncation, detail action label fit)
- [x] Offline/backend-unreachable state verified to show inline error + retry (no crash)
- [x] Release APK built (`mobile/build/app/outputs/flutter-apk/app-release.apk`)
- [x] README and roadmap updated to reflect actual MVP behavior and limits

---

## Post-MVP / Next hardening (not done)

- [ ] Push/email/webhook alerts
- [ ] Refresh token / longer session UX
- [ ] Multi-region / distributed checks
- [ ] Better pagination/filters and historical analytics
- [ ] Role/team support
- [ ] CI pipeline (lint + tests) and release hardening
- [ ] Production deployment config and observability

## Conventions

1. Update `docs/architecture.md` with behavioral/API changes.
2. Keep slices vertical and test-backed.
3. No secrets in git (`.env` stays local).
4. Prefer pinned dependencies; avoid opportunistic upgrades.
5. Do not claim unimplemented features in docs/UI.
