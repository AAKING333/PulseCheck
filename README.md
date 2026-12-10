# PulseCheck

Mobile-first website and API monitoring MVP. Register HTTP(S) endpoints, see whether they are up, review response times and uptime, and track downtime incidents.

## Status (MVP)

Implemented end-to-end as a local MVP:
- Flask API + PostgreSQL backend (Docker)
- APScheduler-based monitor checks (single-process scheduler)
- Flutter Android client (debug/release APK buildable)

Not a production uptime/SLA product.

## What Works (MVP capabilities)

- User registration/login with JWT auth (24h token lifetime) and `/me` session restore
- Create, edit, delete, pause/resume monitored HTTP(S) targets
- Manual "check now" action
- Scheduled checks with persisted `check_results`
- Incident open/resolve tracking (basic downtime incidents)
- Target list with latest status/latency/HTTP code
- Target detail view with 24h/7d/30d uptime, incident timeline, and recent check history
- Dockerized local backend + Postgres setup

## Known limitations

- No push/email/SMS/webhook alerts
- No multi-region checks (checks run from the single backend host)
- JWT expires after 24h (no refresh token flow yet)
- Single scheduler process by design (no horizontal worker scaling)
- No role/team sharing; single-user ownership per account
- Basic uptime/incident model intended for learning/MVP use

## Repository layout

```text
PulseCheck/
|-- mobile/            # Flutter Android client
|-- backend/           # Flask API + monitoring services (Gunicorn container)
|-- database/          # Postgres bootstrap assets
|-- docs/              # architecture, roadmap, design, QA screenshots
|-- docker-compose.yml # backend + postgres (local dev)
`-- .env.example       # configuration template
```

## Prerequisites (Windows)

- Docker Desktop (Compose v2)
- Flutter SDK + Android Studio / Android SDK (for mobile)
- Python not required on host for normal Docker workflow

## Backend setup (Windows / PowerShell)

```powershell
# 1) Configure local env (never commit .env)
Copy-Item .env.example .env
# Edit .env and set at least:
# - POSTGRES_PASSWORD
# - SECRET_KEY (random)
# Example SECRET_KEY generator:
# python -c "import secrets; print(secrets.token_urlsafe(48))"

# 2) Start Postgres + API
docker compose up -d --build
docker compose ps

# 3) Apply DB migrations
docker compose exec backend alembic upgrade head

# 4) Health check
curl http://localhost:5000/healthz
```

Expected health response:
```json
{"db":"ok","status":"ok"}
```

## Run the Flutter app

```powershell
cd mobile
flutter pub get
```

### Android Emulator

The backend is published on host port `5000`. Android emulator reaches the host via `10.0.2.2`.

```powershell
flutter run -d emulator-5554
```

Default API base URL is already:
`http://10.0.2.2:5000/api/v1`

### Physical Android device (same Wi-Fi / LAN, local backend)

1. Find your PC LAN IP (example: `192.168.1.50`).
2. Allow inbound TCP `5000` in Windows Firewall (Private network).
3. Run/build with the PC URL:

```powershell
flutter run -d <device-id> --dart-define=API_BASE_URL=http://<PC_LAN_IP>:5000/api/v1
```

Or set the Server URL inside the app on the login screen (tap `Server: ...`).

Notes:
- Phone and PC must be on the same network for local-LAN mode.
- Backend must be running (`docker compose ps`).

### Public backend (recommended for real device use)

This removes same-network dependency.

1. Deploy backend publicly (Render blueprint included):
   - Push this repo to GitHub.
   - In Render, create a **Blueprint** from the repo (`render.yaml`).
   - Render provisions Postgres + the API and sets `DATABASE_URL`/`SECRET_KEY`.
2. Confirm health: `https://<your-api>.onrender.com/healthz`
3. Point the app to that URL:
   - In app: login screen -> tap `Server: ...` -> enter `https://<your-api>.onrender.com` (the app adds `/api/v1`), or
   - Build APK with:

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://<your-api>.onrender.com/api/v1
```

Use HTTPS for public deployments.

### USB alternative (physical device)

```powershell
adb reverse tcp:5000 tcp:5000
flutter run -d <device-id> --dart-define=API_BASE_URL=http://127.0.0.1:5000/api/v1
```
## Build Android APK (release)

```powershell
cd mobile
flutter build apk --release
```

Output:
`mobile/build/app/outputs/flutter-apk/app-release.apk`

## Useful backend commands

```powershell
# Logs
docker compose logs -f backend

# Backend tests (inside container)
docker compose exec backend python -m pytest -q

# E2E smoke test script
docker compose exec backend python tests/test_stage2_e2e.py
```

## Security notes

- `.env` is local-only and gitignored; commit only `.env.example`.
- Passwords are hashed with bcrypt.
- JWTs are short-lived (24h) and scoped to API auth.
- This repo is for local development/MVP learning; review before any production use.

