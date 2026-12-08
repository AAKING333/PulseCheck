# PulseCheck — Implementation Roadmap

**Status:** Stage 0 complete (scaffold + architecture). Stage 1 not started.
**Reference:** `docs/architecture.md` is the contract for everything below.

Slices are ordered so each one is demonstrable on its own. No slice depends on unfinished work in a later slice.

---

## Stage 0 — Workspace & architecture (complete)

- [x] Directory tree: `mobile/`, `backend/`, `database/`, `docs/`
- [x] `docs/architecture.md` (system, schema, API, security, monitoring, networking)
- [x] `.env.example`, `.gitignore`, `docker-compose.yml`
- [x] Git repository initialized and pushed to `github.com/AAKING333/PulseCheck`

**Exit criteria:** a new developer can read the architecture doc and explain how a check travels from scheduler to Postgres to the app. Met.

---

## Stage 1 — Backend API & Database Foundation

**Goal:** a running, tested Flask API on PostgreSQL that supports accounts and target CRUD with real ownership isolation — *before* any checks are executed.

**Definition of done (demo script):**
1. `docker compose up -d` starts `database` (healthy) and `backend`.
2. `GET /healthz` → `200 {"status":"ok","db":"ok"}`.
3. Register → receive JWT → call `GET /api/v1/auth/me` → `200`.
4. Create a target → list shows it with `latest_check: null`.
5. A second account cannot read, patch, or delete the first account's target (`404` each time).
6. `pytest` passes against a disposable test database.

### Stage 1 work items

| # | Task | Output | Notes |
|---|---|---|---|
| 1.1 | Container build | `backend/Dockerfile`, `backend/.dockerignore`, `backend/requirements.txt` | Python 3.12-slim, Gunicorn 1 worker / 4 threads. Ends with a container that starts (initially failing on missing `wsgi.py` — expected until 1.3). |
| 1.2 | App factory & config | `backend/wsgi.py`, `backend/app/__init__.py`, `app/config.py`, `app/extensions.py` | Load env, init SQLAlchemy + Alembic + bcrypt, register error handlers, register `/healthz`. No scheduler yet (`ENABLE_SCHEDULER` honoured but `False` until Stage 2). |
| 1.3 | Database models | `app/models/{user,target,check_result,incident}.py` | Mirror §2 exactly: UUID PKs, identity PKs, cascades, checks, composite indexes, partial unique index for open incidents. |
| 1.4 | Alembic baseline | `backend/migrations/` + first revision | `alembic upgrade head` on an empty DB. Verify indexes exist in `pg_indexes`. Run manually — never on container start. |
| 1.5 | Error & validation layer | `app/common/errors.py`, `app/common/validation.py` | Single `ApiError`, the error envelope from §3.1, `request_id`, JSON 404/405/500 handlers. |
| 1.6 | Auth vertical slice | `app/api/v1/auth.py`, `app/services/auth_service.py`, `app/common/auth_guard.py` | Register (409 on duplicate), login (identical 401 for both failure modes), `me`, bcrypt cost 12, 72-byte password cap, JWT `sub/iat/exp/jti/type`, 24 h TTL, `@require_auth` decorator. |
| 1.7 | Targets vertical slice | `app/api/v1/targets.py`, `app/services/target_service.py` | List with `LATERAL` latest-check join, create, detail, patch, delete. URL/method/interval/timeout validation. Ownership in every WHERE clause; 404 for foreign resources. |
| 1.8 | Tests | `backend/tests/` | Fixtures: app with `TestConfig`, transactional DB, `auth_client`. Cover: register/login/me, duplicate email, invalid password, missing token, expired token, cross-user 404s, target validation, cascade delete. Target ≥ 25 meaningful tests. |
| 1.9 | Developer ergonomics | `.env` local copy, `backend/README.md` or root README section | Exact commands: build, migrate, test, curl smoke script. Keep README truthful — no features that do not exist yet. |

### Acceptance checks (copy-paste)

```powershell
docker compose up -d --build
docker compose ps                                  # both services, database healthy
curl http://localhost:5000/healthz

$body = '{"email":"dev@example.com","password":"correct-horse"}'
curl -X POST http://localhost:5000/api/v1/auth/register -H "Content-Type: application/json" -d $body

# capture token, then:
curl http://localhost:5000/api/v1/targets -H "Authorization: Bearer $env:TOKEN"
```

### Explicitly NOT in Stage 1

- No APScheduler loop, no outbound checks, no `check_results` writes.
- No uptime or incident endpoints (tables and indexes exist; endpoints arrive with the data that fills them).
- No Flutter code.
- No `check_results` cleanup job.

**Why:** the monitoring engine is only trustworthy once auth and ownership are provably correct. Building checks on unverified tenancy would mix two failure modes.

---

## Stage 2 — Monitoring Engine (single monitoring path)

**Goal:** enabled targets are checked every N seconds and the results are visible through the API.

| # | Task |
|---|---|
| 2.1 | `app/monitoring/checker.py` — 5 s bounded request, outcome classification, sanitized failure detail |
| 2.2 | `app/monitoring/scheduler.py` — BackgroundScheduler, single-instance guard, `check:{target_id}` jobs, stagger, coalesce, max_instances=1 |
| 2.3 | `app/monitoring/job_sync.py` — startup rebuild + add/reschedule/remove on target writes |
| 2.4 | Postgres advisory lock around each check |
| 2.5 | Incident open/continue/resolve transaction with `SELECT FOR UPDATE` |
| 2.6 | `GET /targets/{id}/checks` cursor pagination |
| 2.7 | `GET /targets/{id}/uptime` (count-based formula + incident-derived `downtime_minutes`) |
| 2.8 | `GET /targets/{id}/incidents` |
| 2.9 | Tests: fake HTTP server for up/redirect/500/timeout/DNS failure; incident lifecycle; no duplicate open incidents; uptime math edge cases |

**Exit criteria:** add `https://example.com`, wait one interval, see `latest_check.is_up = true`; point a target at a closed port, see `is_up = false`, an open incident, and a non-null failure detail; patch `is_enabled: false` and confirm checks stop.

---

## Stage 3 — Flutter Client (vertical slice, read + write)

**Goal:** the demo path works on an emulator against the real backend.

| # | Task |
|---|---|
| 3.1 | `flutter create --no-pub --org com.pulsecheck --project-name pulsecheck --platforms android .` in `mobile/` (user-owned PowerShell; agent shell hung previously) |
| 3.2 | `lib/core/config.dart` with `API_BASE_URL` dart-define; debug `network_security_config.xml` |
| 3.3 | API client, JSON models, token interceptor, 401 → logout |
| 3.4 | `flutter_secure_storage` token persistence |
| 3.5 | Login / register screens with field validation and error states |
| 3.6 | Target list: loading, empty, error, offline; status pill from `latest_check` |
| 3.7 | Target detail: latest result, history list, uptime summary, incidents |
| 3.8 | Add / edit / delete target with confirmation and pause toggle |

**Exit criteria:** emulator (10.0.2.2) and a physical device (LAN IP) both complete register → add target → view status → view history.

---

## Stage 4 — Hardening & polish (after the three vertical slices)

Import/export or CSV of history, empty-state copy pass, rate-limit tuning, structured logging with request IDs, retention job, CI (lint + pytest), release build with cleartext disabled, and a README that matches shipped behavior.

---

## Conventions for every stage

1. Update `docs/architecture.md` in the same PR as any behavioral change.
2. One vertical slice per PR; tests with the slice, not afterwards.
3. No secrets in git; `.env` stays local.
4. Prefer pinned dependencies; no opportunistic upgrades.
5. If a task starts requiring a deferred feature (refresh tokens, workers, alerts), stop and raise it rather than implementing it silently.
