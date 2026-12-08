# PulseCheck — Project Rules

These are non-negotiable guardrails for every change. When a rule conflicts with
convenience, the rule wins.

## 1. No hardcoded secrets
- All runtime parameters come from environment variables (see `.env.example`).
- Never commit `.env`, real credentials, tokens, keys, or passwords.
- `SECRET_KEY` and DB credentials must be generated per environment; the app
  must refuse to start in non-development mode on a known placeholder.

## 2. Clean architectural boundaries
- **Routes** (`app/routes/`, `app/api/`): parse/validate HTTP input, call a
  service, return the response envelope. No SQL, no business rules.
- **Services/domain** (`app/services/`, `app/monitoring/`): business logic,
  scheduling decisions, ownership checks. No `request`/`jsonify`.
- **Models** (`app/models.py`): schema mappings, constraints, relationships.
  No HTTP concerns.
- Keep dependencies flowing inward: route → service → model.

## 3. Schema changes only via Alembic
- Every schema change is an Alembic migration under `backend/alembic/versions/`.
- Never `db.create_all()` in app startup; never edit an applied migration.
- Run migrations explicitly (`alembic upgrade head`) — never on container start.

## 4. The four core models are fixed (MVP)
Only these tables exist unless `docs/architecture.md` is updated first:
`users`, `monitored_targets`, `check_results`, `incidents`.
Field names, types, and constraints follow `docs/architecture.md` §2.

## 5. Operational discipline
- Single scheduler process: Gunicorn `-w 1 --threads 4`, Flask never with `--reload`.
- Pin dependencies; do not opportunistically upgrade.
- One vertical slice per change; tests land with the slice.
- Keep docs/README truthful — do not describe unimplemented behavior as available.
- Prefer the smallest change that satisfies the slice; no speculative features.
