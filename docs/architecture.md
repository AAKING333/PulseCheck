# PulseCheck — System Architecture

| | |
|---|---|
| **Status** | v1 — initial architecture baseline |
| **Last updated** | 2026-12-08 |
| **Scope** | MVP: single-user-owned targets, HTTP(S) availability checks, history, uptime, incidents |
| **Source of truth** | This document. When code and this document disagree, one of them must be corrected in the same pull request. |

> This document is a **specification only**. It intentionally contains no application code and no migration files. SQL shown here is a schema definition for discussion; the executable version will land as Alembic migrations in Stage 1.

---

## 1. System Architecture

### 1.1 Components

| Component | Technology | Responsibility |
|---|---|---|
| **Mobile client** | Flutter 3.x / Dart 3.x (Android) | Registration/login, target CRUD, status & history views, uptime/incident presentation. Never performs scheduled checks. |
| **Backend API** | Python 3.12, Flask 3.x, application-factory + Blueprints | Stateless-ish REST API under `/api/v1`, JWT auth, ownership enforcement, validation. |
| **Scheduler / worker** | APScheduler 3.x `BackgroundScheduler`, **in-process** with Flask | Periodic HTTP(S) checks of enabled targets, writes `check_results`, opens/closes `incidents`. |
| **Database** | PostgreSQL 16 | Durable storage for accounts, targets, checks, incidents. |
| **Local orchestration** | Docker Compose v2 | `backend` (Flask + scheduler) and `database` (Postgres 16). The APK is **not** a Compose service and does not run in a container. |

### 1.2 Why an in-process scheduler (and its constraint)

The scheduler runs inside the backend process. This removes a second deployable unit and lets the monitoring loop reuse the same connection pool and configuration.

The non-negotiable constraint: **exactly one scheduler instance may run at a time.** Two processes each running the scheduler would produce duplicate checks and racy incident transitions. Therefore:

- The container runs Gunicorn with `--workers 1 --threads 4` (concurrency via threads, not processes).
- The Flask dev server is always started with `--no-reload` (the reloader forks a child process and would double-start the scheduler).
- Scheduler startup is guarded by `ENABLE_SCHEDULER` (default `true`) and a process-level flag set in the app factory.
- Cross-process safety net: each check acquires a Postgres advisory lock (`pg_try_advisory_lock`), so even an accidental second process skips rather than duplicates work.

Scaling out to multiple API replicas later requires extracting the worker into a separate service — explicitly deferred (see §12).

### 1.3 Request flow

```
Flutter (Android)
   │  HTTPS/HTTP + JSON,  Authorization: Bearer <JWT>
   ▼
Flask app  ── /api/v1/... ──►  services  ──►  SQLAlchemy  ──►  PostgreSQL 16
   │                                                              ▲
   │  BackgroundScheduler (thread)                                │
   └── every N seconds ──► requests.Session ──► target URL ───────┘
                              │
                              └── 5 s timeout, 200–299 = UP
```

Check execution is **outbound** from the backend only. The mobile app reads persisted results; it never calls monitored URLs.

### 1.4 Planned backend layout

```
backend/
├── wsgi.py                  # exports `app` for Gunicorn
├── app/
│   ├── __init__.py          # create_app(): config, extensions, blueprints, scheduler
│   ├── config.py            # env-driven Config/TestConfig
│   ├── extensions.py        # db, migrate, bcrypt, limiter
│   ├── models/              # SQLAlchemy models: user, target, check_result, incident
│   ├── api/v1/              # auth, targets, checks, uptime, incidents blueprints
│   ├── services/            # auth_service, target_service, uptime_service, incident_service
│   ├── monitoring/          # scheduler.py, checker.py, job_sync.py
│   └── common/              # errors.py, validation.py, auth_guard.py
├── migrations/              # Alembic
├── tests/                   # pytest
├── requirements.txt
└── Dockerfile
```

Layering rule: **API → service → model**. Blueprints never build SQLAlchemy queries directly beyond simple lookups, and services never touch `request`/`jsonify`.

### 1.5 Container topology

```
docker network: pulsecheck_net
┌──────────────────────────────┐        ┌──────────────────────────────┐
│ backend  (python:3.12-slim)  │        │ database (postgres:16-alpine)│
│ gunicorn, 1 worker, 4 threads│───────►│  :5432  volume: pgdata       │
│ :5000 published              │  TCP   │  healthcheck: pg_isready     │
└──────────────────────────────┘        └──────────────────────────────┘
        ▲  host port 5000
        │
  Android emulator (10.0.2.2:5000) or physical device (LAN IP:5000)
```

---

## 2. Database Schema

### 2.1 Conventions

- All timestamps are `TIMESTAMPTZ` stored in UTC. The API emits RFC 3339 with `Z`; the client renders local time.
- Primary keys: `UUID` (`gen_random_uuid()`, built into PG13+) for externally referenced entities (`users`, `monitored_targets`) so IDs in URLs are not enumerable. `BIGINT GENERATED ALWAYS AS IDENTITY` for high-volume append-only tables (`check_results`, `incidents`) for index locality.
- `ON DELETE CASCADE` from `users` → `monitored_targets` → `check_results`/`incidents`: deleting a target or account removes its history. This is the documented MVP retention policy (no soft delete).
- `updated_at` is maintained by the application layer (not triggers) to keep behavior visible in code.
- Enumerations are `VARCHAR` + `CHECK` constraints rather than native `ENUM` types, so adding a value is a cheap constraint change in a migration.

### 2.2 `users`

| Column | Type | Constraints |
|---|---|---|
| `id` | `UUID` | PK, `DEFAULT gen_random_uuid()` |
| `email` | `VARCHAR(254)` | `NOT NULL`, `UNIQUE`, `CHECK (email = lower(email))` |
| `password_hash` | `TEXT` | `NOT NULL` (bcrypt, 60 chars) |
| `display_name` | `VARCHAR(100)` | `NULL` |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT TRUE` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

Indexes: `UNIQUE (email)`. Emails are normalized to lowercase before insert/compare — the API is case-insensitive on login.

### 2.3 `monitored_targets`

| Column | Type | Constraints |
|---|---|---|
| `id` | `UUID` | PK, `DEFAULT gen_random_uuid()` |
| `user_id` | `UUID` | `NOT NULL`, FK → `users(id)` `ON DELETE CASCADE` |
| `name` | `VARCHAR(100)` | `NOT NULL`, `CHECK (length(trim(name)) > 0)` |
| `url` | `TEXT` | `NOT NULL`, `CHECK (url ~* '^https?://')` |
| `method` | `VARCHAR(4)` | `NOT NULL DEFAULT 'GET'`, `CHECK (method IN ('GET','HEAD'))` |
| `check_interval_seconds` | `INTEGER` | `NOT NULL DEFAULT 300`, `CHECK (BETWEEN 60 AND 86400)` |
| `timeout_seconds` | `SMALLINT` | `NOT NULL DEFAULT 5`, `CHECK (BETWEEN 1 AND 30)` |
| `is_enabled` | `BOOLEAN` | `NOT NULL DEFAULT TRUE` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

Indexes / constraints:

- `UNIQUE (user_id, lower(url))` — the same endpoint cannot be registered twice by one user.
- `INDEX (user_id, is_enabled)` — list view and scheduler startup query.
- `INDEX (is_enabled) WHERE is_enabled` — partial index used to rebuild scheduler jobs at boot.

"Latest status" is **not** denormalized onto this table. The list endpoint reads it with a `LATERAL` join that picks the newest `check_results` row per target. This keeps a single source of truth; at MVP scale (tens of targets × thousands of checks) it is well within budget, and a cache column can be added later without an API change.

### 2.4 `check_results`

| Column | Type | Constraints |
|---|---|---|
| `id` | `BIGINT` | PK, `GENERATED ALWAYS AS IDENTITY` |
| `target_id` | `UUID` | `NOT NULL`, FK → `monitored_targets(id)` `ON DELETE CASCADE` |
| `checked_at` | `TIMESTAMPTZ` | `NOT NULL` — check start (scheduler tick) |
| `finished_at` | `TIMESTAMPTZ` | `NOT NULL`, `CHECK (finished_at >= checked_at)` |
| `is_up` | `BOOLEAN` | `NOT NULL` |
| `status_code` | `SMALLINT` | `NULL` (absent on DNS/timeout/TLS failures) |
| `response_time_ms` | `INTEGER` | `NULL`, `CHECK (response_time_ms >= 0)` — absent when no response was received |
| `outcome` | `VARCHAR(32)` | `NOT NULL`, `CHECK (outcome IN ('up','http_error','timeout','dns_error','connection_error','tls_error','redirect_error','internal_error'))` |
| `failure_reason` | `TEXT` | `NULL`, truncated to 500 chars by the writer (never secrets, never full headers) |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` — ingestion time |

Indexes:

- `INDEX (target_id, checked_at DESC, id DESC)` — history pagination and "latest N" queries (the dominant access path).
- `INDEX (target_id) WHERE NOT is_up` — incident analysis and uptime debugging.
- Retention: rows older than `CHECK_RETENTION_DAYS` (default 90) are pruned by a nightly maintenance job (Stage 2+). Documented here so the uptime window is bounded by real data.

### 2.5 `incidents`

| Column | Type | Constraints |
|---|---|---|
| `id` | `BIGINT` | PK, `GENERATED ALWAYS AS IDENTITY` |
| `target_id` | `UUID` | `NOT NULL`, FK → `monitored_targets(id)` `ON DELETE CASCADE` |
| `started_at` | `TIMESTAMPTZ` | `NOT NULL` — `checked_at` of the first failing check |
| `resolved_at` | `TIMESTAMPTZ` | `NULL`, `CHECK (resolved_at IS NULL OR resolved_at >= started_at)` |
| `duration_seconds` | `INTEGER` | `NULL`, `CHECK (duration_seconds IS NULL OR duration_seconds >= 0)` — set when the incident is resolved; `NULL` while open |
| `cause` | `VARCHAR(32)` | `NOT NULL` — `outcome` of the first failing check |
| `last_error` | `TEXT` | `NULL` — most recent failure detail while open |
| `opening_check_id` | `BIGINT` | `NULL`, FK → `check_results(id)` `ON DELETE SET NULL` |
| `resolving_check_id` | `BIGINT` | `NULL`, FK → `check_results(id)` `ON DELETE SET NULL` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

Indexes / constraints:

- `UNIQUE INDEX incidents_one_open_per_target ON incidents (target_id) WHERE resolved_at IS NULL` — **the** invariant: at most one open incident per target. Enforced by the database, not just by application logic.
- `INDEX (target_id, started_at DESC)` — incident list per target.
- `duration_seconds` is stored as an explicit nullable integer. It is populated on resolution (`resolved_at - started_at`, whole seconds) and remains `NULL` for open incidents. Clients may also compute live duration for open incidents from `started_at`.

### 2.6 Referential summary

```
users 1 ──── * monitored_targets 1 ──── * check_results
                      │                        ▲ (opening/resolving_check_id, SET NULL)
                      └──────── * incidents ───┘
```

---

## 3. API Specification

### 3.1 Conventions

- Base path: **`/api/v1`**. Unversioned operational route: `GET /healthz`.
- Content type: `application/json` only. Requests with a body must send `Content-Type: application/json`.
- Auth: `Authorization: Bearer <access_token>` on every `/api/v1` route except `auth/register` and `auth/login`.
- IDs in paths are UUIDs. Ownership is enforced in the query (`WHERE user_id = :current_user`); a resource owned by someone else returns **404**, never 403, to avoid existence leaks.
- Timestamps are RFC 3339 UTC, e.g. `2026-12-08T14:03:22Z`.
- Validation: 400 for malformed JSON/query params, 422 for semantically invalid fields (with field-level details).

**Success envelope**

```json
{ "data": { }, "meta": { } }
```

`meta` is always present (may be `{}`); paginated endpoints fill it.

**Error envelope**

```json
{
  "error": {
    "code": "validation_error",
    "message": "One or more fields are invalid.",
    "details": [ { "field": "url", "issue": "must use http or https" } ]
  },
  "request_id": "4f1c9a0e2b7d4c1f"
}
```

| `code` | HTTP | Meaning |
|---|---|---|
| `validation_error` | 400 / 422 | Bad JSON, bad query params, invalid field values |
| `unauthorized` | 401 | Missing, expired, or malformed token; bad credentials |
| `not_found` | 404 | Resource absent or not owned by caller |
| `conflict` | 409 | Email already registered; duplicate target URL |
| `rate_limited` | 429 | Auth rate limit exceeded |
| `internal_error` | 500 | Unhandled failure (never leaks a stack trace) |

### 3.2 Auth

#### `POST /api/v1/auth/register`
Body: `{ "email": "a@b.com", "password": "…", "display_name": "Ava" }` (display_name optional)

`201 Created`
```json
{
  "data": {
    "user": { "id": "…", "email": "a@b.com", "display_name": "Ava", "created_at": "…" },
    "access_token": "eyJ…",
    "token_type": "Bearer",
    "expires_in": 86400
  },
  "meta": {}
}
```
Errors: `409 conflict` (email taken), `422 validation_error` (password < 8 chars or > 72 bytes, bad email).

#### `POST /api/v1/auth/login`
Body: `{ "email": "a@b.com", "password": "…" }`

`200 OK` — same payload shape as register. Wrong email and wrong password both return `401 unauthorized` with an identical message (no account enumeration).

#### `GET /api/v1/auth/me`
`200 OK` → `{ "data": { "user": { … } }, "meta": {} }`

#### Logout
Client-side: delete the token from secure storage and clear in-memory state. There is no server call, because access tokens are stateless (§4). This is a documented, accepted MVP tradeoff.

### 3.3 Targets

Target object:

```json
{
  "id": "9b0f…",
  "name": "Public API",
  "url": "https://api.example.com/health",
  "method": "GET",
  "check_interval_seconds": 300,
  "timeout_seconds": 5,
  "is_enabled": true,
  "created_at": "2026-12-08T10:00:00Z",
  "updated_at": "2026-12-08T10:00:00Z",
  "latest_check": {
    "checked_at": "2026-12-08T14:03:22Z",
    "is_up": true,
    "status_code": 200,
    "response_time_ms": 182,
    "outcome": "up"
  }
}
```

`latest_check` is `null` when no check has run yet (the client must show an explicit "no data yet" state, not "down").

| Method | Path | Purpose | Success |
|---|---|---|---|
| `GET` | `/targets` | List caller's targets + `latest_check` | `200`, `meta: { count }` |
| `POST` | `/targets` | Create target | `201` |
| `GET` | `/targets/{id}` | Target detail | `200` |
| `PATCH` | `/targets/{id}` | Partial update (`name`, `url`, `method`, `check_interval_seconds`, `timeout_seconds`, `is_enabled`) | `200` |
| `DELETE` | `/targets/{id}` | Delete target and its history | `204` |

`POST` body:
```json
{ "name": "Public API", "url": "https://api.example.com/health",
  "method": "GET", "check_interval_seconds": 300, "timeout_seconds": 5 }
```

Validation rules: scheme must be `http`/`https`; host required; no credentials embedded in the URL; `name` 1–100 chars; interval 60–86400; timeout 1–30. `PATCH` with `is_enabled: false` pauses monitoring; `true` resumes it (scheduler job is added or removed on write).

### 3.4 Check history

#### `GET /api/v1/targets/{id}/checks`
Query: `from`, `to` (RFC 3339, default `to = now`, `from = to − 24h`, max range 30 days), `limit` (default 50, max 200), `cursor` (opaque; encodes `checked_at` + `id`).

`200 OK`
```json
{
  "data": {
    "checks": [
      { "id": 10432, "checked_at": "…", "finished_at": "…", "is_up": true,
        "status_code": 200, "response_time_ms": 182, "outcome": "up",
        "failure_reason": null }
    ]
  },
  "meta": { "next_cursor": "eyJ0cyI6…", "has_more": true, "limit": 50 }
}
```
Ordering is always `checked_at DESC, id DESC`.

### 3.5 Uptime metrics

#### `GET /api/v1/targets/{id}/uptime`
Query: `window` (`1h|24h|7d|30d`, default `24h`) **or** explicit `from`/`to`. `window` and `from`/`to` are mutually exclusive (`422` if both supplied).

`200 OK`
```json
{
  "data": {
    "window": { "from": "2026-12-07T14:00:00Z", "to": "2026-12-08T14:00:00Z" },
    "total_checks": 288,
    "up_checks": 285,
    "down_checks": 3,
    "uptime_percent": 98.96,
    "avg_response_time_ms": 214,
    "incident_count": 1,
    "downtime_minutes": 7
  },
  "meta": {}
}
```

`uptime_percent` is `null` when `total_checks = 0` (the client shows "no data", never 100 % or 0 %).

### 3.6 Incidents

#### `GET /api/v1/targets/{id}/incidents`
Query: `status` (`open|resolved|all`, default `all`), `limit` (default 50, max 200), `cursor`.

```json
{
  "data": {
    "incidents": [
      { "id": 41, "target_id": "…", "started_at": "…", "resolved_at": "…",
        "duration_seconds": 420, "cause": "timeout",
        "last_error": "read timeout after 5s", "is_ongoing": false }
    ]
  },
  "meta": { "next_cursor": null, "has_more": false, "limit": 50 }
}
```

### 3.7 Operational

| Method | Path | Purpose |
|---|---|---|
| `GET` | `/healthz` | Liveness for Compose healthcheck and uptime probes. Returns `{"status":"ok","db":"ok"}`; `503` if the DB is unreachable. Not authenticated, no versioning. |

---

## 4. Authentication & Security

### 4.1 Password storage

- Library: `bcrypt` (the `bcrypt` package directly, not a wrapper that falls back to PBKDF2).
- Work factor: **12**. Cost is tuned at deploy time and stored per hash, so raising it later does not invalidate existing users.
- Passwords are never logged, never echoed back, and never included in error details.
- **72-byte limit**: bcrypt silently truncates beyond 72 bytes. The API rejects passwords longer than 72 bytes at validation time rather than accepting two different passwords that hash identically.
- Minimum length 8 characters. No composition rules (length beats forced symbols).

### 4.2 JWT design

| Claim | Value |
|---|---|
| `sub` | user UUID |
| `iat` | issued-at (epoch) |
| `exp` | `iat + ACCESS_TOKEN_TTL` (default **86400 s = 24 h**) |
| `jti` | random UUID (for future revocation support) |
| `type` | `"access"` — rejected if anything other than this |

- Algorithm: **HS256**, key = `SECRET_KEY` (≥ 32 random bytes, `python -c "import secrets;print(secrets.token_urlsafe(48))"`).
- The server decodes with `algorithms=["HS256"]` explicitly (no `none`, no key confusion) and verifies `exp`, `type`, and that `sub` maps to an existing, active user.
- **Why no refresh token in the MVP:** a refresh token requires server-side rotation state (a `refresh_tokens` table) to be meaningful. A single 24 h access token keeps the schema at the four specified tables. Consequence, accepted and documented: a stolen token is valid until expiry. Post-MVP upgrade path: short-lived access token (15 min) + rotating refresh token table with `jti` blocklist.
- Logout is local token deletion. There is no server-side revocation in the MVP; do not claim otherwise in UI copy.

### 4.3 Token handling in Flutter

- Storage: `flutter_secure_storage` (Android Keystore-backed `EncryptedSharedPreferences`). **Never** `SharedPreferences`, never a file, never a log.
- Keys stored: `access_token` and a cached, non-sensitive `user` JSON (id, email, display name). Nothing else.
- Lifecycle:
  1. On app start, read the token; if absent → login screen.
  2. Attach `Authorization: Bearer <token>` via a single HTTP interceptor/client wrapper, not per-call.
  3. On any `401`: clear storage, cancel in-flight requests, navigate to login, show a non-blocking "session expired" message.
  4. On logout: delete from secure storage, clear in-memory state, pop to login.
- The token is never placed in URLs, query strings, or WebViews.
- Android backup: set `android:allowBackup="false"` (or exclude secure-storage files) so encrypted blobs are not restored onto another device.

### 4.4 Transport and API hardening

- Local dev is plain HTTP (documented, unavoidable with the emulator loopback). Production requires TLS terminated at a reverse proxy; `SECRET_KEY` and DB credentials come from the environment, never source.
- Cleartext HTTP is permitted **only** in the debug manifest via a `network_security_config.xml` limited to `10.0.2.2` and the developer's LAN subnet — not with a blanket `usesCleartextTraffic="true"` in release.
- `Flask-Limiter`: `5/min` on `auth/login` and `auth/register` per IP (in-memory in dev, Redis-backed if ever multi-process).
- CORS: disabled for the mobile client (native apps do not send `Origin`); enable a narrow allowlist only if a web client appears.
- Input validation at the edge (`common/validation.py`): type, length, URL scheme/host, JSON shape. Unknown fields are ignored, not echoed.
- SQLAlchemy parameterized queries only; no string-built SQL.
- Logging: request ID, method, path, status, duration, user id. Never tokens, passwords, or `Authorization` headers.
- Responses include `X-Content-Type-Options: nosniff`; no server version banner.
- Dependency discipline: pinned versions in `requirements.txt`, no auto-upgrades (also a PRD constraint given unreliable connectivity).

---

## 5. Monitoring Engine

### 5.1 Scheduler lifecycle

```
create_app()
  ├─ create/verify DB pool
  ├─ if ENABLE_SCHEDULER:
  │    scheduler = BackgroundScheduler(timezone="UTC",
  │                                    job_defaults={coalesce: True,
  │                                                  max_instances: 1,
  │                                                  misfire_grace_time: 30})
  │    sync_jobs()            ← load enabled targets from DB, add one job each
  │    scheduler.start()
  └─ register atexit/teardown → scheduler.shutdown(wait=False)
```

- Job id: `check:{target_id}`; trigger: `IntervalTrigger(seconds=target.check_interval_seconds)`.
- `replace_existing=True` so `sync_jobs()` and per-target writes are idempotent.
- **Stagger**: a new/edited target's `next_run_time` is `now + random(0, 5) s` so saving ten targets does not fire ten simultaneous checks.
- On target create/update/enable → add or reschedule the job. On disable/delete → `remove_job` if present (ignore `JobLookupError`).
- Startup rebuild is the recovery mechanism: there is no persisted job queue. Checks missed while the backend was down are **not** backfilled — history simply has a gap, and the gap is visible in the data. This is documented behavior, not a bug.
- `coalesce=True` + `max_instances=1` means a slow check never stacks up: at most one run per target at a time.

### 5.2 A single check

```
1. acquire pg_try_advisory_lock(hashtext('check:'||target_id))
     └─ false → skip this tick (another process/thread is checking)
2. checked_at = utcnow(); t0 = monotonic()
3. requests.request(method, url,
       timeout=(3.05, 5),        # (connect, read) — 5 s hard cap
       allow_redirects=True, max_redirects=5,
       headers={"User-Agent": "PulseCheck/0.1"},
       verify=True, stream=False)
4. response_time_ms = round((monotonic()-t0)*1000)
5. is_up = 200 <= status_code <= 299
6. write check_results row (always, including failures)
7. incident transition (§5.4) in the same transaction
8. release advisory lock
```

**Timeout policy (explicit):** every check is bounded by **5 seconds** end-to-end for the read phase, with a 3.05 s connect cap. There are no automatic retries within a check — a retry would double the worst-case latency and make "5 s timeout" false. The next scheduled tick *is* the retry. A target's `timeout_seconds` column defaults to 5 and is clamped to 1–30; the engine applies `min(timeout_seconds, 5)` for the read timeout in the MVP so the documented policy is always true.

**Success criteria:** the final response status (after up to 5 redirects) is **200–299**. Redirects are followed; 3xx is never treated as up on its own. 429/5xx are down (`http_error`). A DNS failure, refused connection, TLS error, or timeout is down with its own `outcome` and `response_time_ms = null` where no response arrived.

**Failure detail** is a short, sanitized string (`"read timeout after 5s"`, `"connection refused"`, `"SSL certificate verify failed"`) truncated to 500 chars. No request headers, no cookies, no response bodies.

### 5.3 Response time definition

Measured from immediately before the request is issued to the moment response headers are available (`stream=False`, headers received). Body download is not included, so a large page does not inflate availability latency. This is stated in the API docs and used consistently by `avg_response_time_ms`.

### 5.4 Incident trigger / recovery

State machine per target, evaluated inside the write transaction:

```
                   failing check
   (no open) ───────────────────────► OPEN
       ▲                               │  │
       │                        failing│  │ succeeding
       │                               ▼  ▼
       └────────── closing ────────  (stay) RESOLVED
```

- **Open:** if the check failed and no open incident exists → insert one with `started_at = checked_at`, `cause = outcome`, `last_error = failure_reason`, `opening_check_id = result.id`.
- **Continue:** if failed and an incident is open → update `last_error` and `updated_at` only. No new row.
- **Resolve:** if the check succeeded and an incident is open → set `resolved_at = finished_at`, `resolving_check_id = result.id`, `last_error` unchanged.
- There is **no flap suppression** in the MVP: one failing check opens an incident, one succeeding check closes it. A target with a 5-minute interval therefore produces incidents on a 5-minute granularity. (Post-MVP: `FAILURES_TO_OPEN` / `SUCCESSES_TO_CLOSE` thresholds.)
- Concurrency: the partial unique index on open incidents plus `SELECT … FOR UPDATE` on the open incident row guarantee that two racing checks cannot create two incidents.

### 5.5 Uptime calculation (canonical)

For a window `[from, to)` and a target:

```
total_checks = count(check_results) where from <= checked_at < to
up_checks    = count(... where is_up = true)
uptime_%     = round(100.0 * up_checks / total_checks, 2)     -- null when total_checks = 0
```

- Count-based, not duration-based. It answers "of the observations we made, what fraction were healthy", which is honest about sampling rate: a 60 s target and a 3600 s target are both 100 % uptime when never failing.
- Example: 288 checks in 24 h at a 300 s interval, 3 failures → `285/288 = 98.96 %`.
- `downtime_minutes` in the uptime payload is duration-based and derived from incidents clipped to the window: `sum(min(resolved_at or now, to) - max(started_at, from))`. It complements the count-based percentage rather than replacing it. Both numbers are documented in the response so the client never has to guess.
- No data → `uptime_percent: null`, `total_checks: 0`.

---

## 6. Local Networking (Android ⇄ Backend)

| Client | Base URL | Notes |
|---|---|---|
| **Android emulator (AVD)** | `http://10.0.2.2:5000/api/v1` | `10.0.2.2` is the emulator's alias for the host machine's loopback. `localhost` inside the emulator is the emulator itself. |
| **Physical device, same Wi‑Fi** | `http://<host-LAN-IPv4>:5000/api/v1` | Find the host IP with `ipconfig` (e.g. `192.168.1.42`). Backend must bind `0.0.0.0` (Compose publishes `5000:5000`, already bound that way). |
| **Physical device via USB** | `http://127.0.0.1:5000/api/v1` | Requires `adb reverse tcp:5000 tcp:5000`. Most reliable when Wi‑Fi is isolated or firewalled. |
| **Flutter Windows/Chrome (debug only)** | `http://localhost:5000/api/v1` | Not a shipping target. |

**Windows firewall:** the first time the container binds port 5000, Windows Defender may block inbound LAN traffic. For a physical device, allow inbound TCP 5000 on the *Private* profile. Without this, the emulator works and the phone times out — a common false alarm.

**Configuration in Flutter:** one compile-time constant, overridable without code edits:

```
flutter run --dart-define=API_BASE_URL=http://192.168.1.42:5000/api/v1
```

Default in `lib/core/config.dart`: `http://10.0.2.2:5000/api/v1`. The trailing `/api/v1` is part of the constant; the client never hardcodes paths relative to the host.

**Cleartext HTTP:** Android 9+ blocks it. Add `android/app/src/debug/res/xml/network_security_config.xml` allowing cleartext only for `10.0.2.2`, `127.0.0.1`, and the LAN subnet, referenced from the **debug** manifest. Release builds keep cleartext disabled.

**Database port:** published as `127.0.0.1:5432` only, so Postgres is never reachable from the LAN. The backend reaches it over the Compose network as `database:5432`.

---

## 7. Configuration

All configuration is environment-driven (`backend/app/config.py`), loaded from `.env` locally and from the container environment in Compose.

| Variable | Used by | Default / rule |
|---|---|---|
| `POSTGRES_USER` | Postgres, backend | `pulsecheck` |
| `POSTGRES_PASSWORD` | Postgres, backend | dev placeholder only; must be replaced |
| `POSTGRES_DB` | Postgres, backend | `pulsecheck` |
| `SECRET_KEY` | JWT signing | ≥ 32 bytes random; app refuses to start on the known placeholder in non-dev mode |
| `DATABASE_URL` | Backend (host runs) | `postgresql+psycopg://…@localhost:5432/pulsecheck` |
| `FLASK_ENV` | Backend | `development` |
| `ACCESS_TOKEN_TTL_SECONDS` | Backend | `86400` |
| `ENABLE_SCHEDULER` | Backend | `true` |
| `CHECK_RETENTION_DAYS` | Maintenance | `90` |
| `CORS_ALLOWED_ORIGINS` | Backend | empty (mobile clients do not need CORS) |

In Compose, `DATABASE_URL` is composed from the `POSTGRES_*` values with host `database`, so the container never inherits a `localhost` URL by accident. `.env.example` documents values; the real `.env` is gitignored.

---

## 8. Non-functional notes

- **Health:** `/healthz` checks DB connectivity; Compose restarts the backend on failure. Monitoring of PulseCheck itself is out of scope.
- **Migrations:** Alembic, run as an explicit step (`alembic upgrade head`) — never automatically on container start, so a bad migration cannot restart-loop the API.
- **Time:** DB and scheduler in UTC; conversion is a client concern.
- **Data retention:** cascade delete on account/target removal; check rows pruned after 90 days. No soft deletes in the MVP.
- **Performance targets (MVP):** target list < 300 ms for 50 targets; history page < 300 ms for 50 rows; uptime query < 500 ms for 30 days at 60 s intervals (~43 k rows) via the composite index.

---

## 9. Deferred decisions (explicitly out of scope now)

1. Notifications (push/email/SMS) and any alert channel.
2. Refresh tokens and server-side revocation.
3. Multi-process / multi-replica scheduling (worker extraction, Redis or DB-backed job store).
4. Retries, flap suppression, and per-target success criteria (custom status ranges, body matching).
5. Teams, sharing, roles, billing, public status pages.
6. Multi-region checks and arbitrary TCP/UDP monitors.
7. Deployment platform, TLS/ingress, backups, and observability beyond structured logs.

Each of these is a deliberate deferral, not an oversight. Do not describe any of them as available in the README or UI.
