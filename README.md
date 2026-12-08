# PulseCheck

Mobile-first website and API monitoring. Register HTTP(S) endpoints, see whether
they are up, review response times and uptime, and track downtime incidents.

**Status: pre-implementation.** Architecture and local infrastructure are defined;
the Flask API, monitoring engine, and Flutter client are not built yet. Nothing in
this repo should be described as a working monitor today.

| Layer | Planned stack | State |
|---|---|---|
| Mobile | Flutter (Android) | not scaffolded |
| API | Flask 3 / Python 3.12 | not implemented |
| Scheduler | APScheduler (in-process) | not implemented |
| Database | PostgreSQL 16 (Docker) | compose service defined |

## Documentation

- [`docs/architecture.md`](docs/architecture.md) — components, database schema, API
  contract, auth/security, monitoring engine, uptime formula, local networking.
- [`docs/roadmap.md`](docs/roadmap.md) — staged vertical-slice plan (Stage 1 is the
  backend API + database foundation).
- [`PROJECT_PRD.txt`](PROJECT_PRD.txt) — product requirements.
- [`PROJECT_CONTEXT_HANDOFF.txt`](PROJECT_CONTEXT_HANDOFF.txt) — environment handoff.

## Local development

Requires Docker Desktop (with Compose) for the backend stack, and Flutter + Android
Studio for the app.

```powershell
# 1. Configure local secrets (never committed)
Copy-Item .env.example .env
# then edit .env: set POSTGRES_PASSWORD and a random SECRET_KEY
#   python -c "import secrets; print(secrets.token_urlsafe(48))"

# 2. Start PostgreSQL 16 and the API container
docker compose up -d --build
docker compose ps

# 3. Health check (available once Stage 1 lands)
curl http://localhost:5000/healthz
```

The backend container mounts `backend/` and runs Gunicorn with **one worker** — the
scheduler must exist exactly once. Do not add `--workers 2`.

### Reaching the API from Android

| Client | Base URL |
|---|---|
| Emulator | `http://10.0.2.2:5000/api/v1` |
| Physical device (same Wi-Fi) | `http://<host-LAN-IP>:5000/api/v1` |
| Physical device (USB) | `adb reverse tcp:5000 tcp:5000`, then `http://127.0.0.1:5000/api/v1` |

See `docs/architecture.md` §6 for firewall and cleartext-HTTP details.

## Repository layout

```
PulseCheck/
├── mobile/            # Flutter Android client (Stage 3)
├── backend/           # Flask API + APScheduler (Dockerfile, deps)
├── database/          # Postgres bootstrap assets (not migrations)
├── docs/              # architecture.md, roadmap.md
├── docker-compose.yml # backend + database, local only
└── .env.example       # documented configuration template
```

## Security notes

- `.env` is gitignored; only `.env.example` with placeholders is committed.
- Passwords are bcrypt-hashed; API access uses short-lived scoped JWTs.
- This is a learning/MVP project — not a production uptime guarantee, and it does
  not yet send alerts.
