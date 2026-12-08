# `database/`

Reserved for PostgreSQL assets that are **not** application migrations.

Planned contents (Stage 1+):

- `init/` — optional `*.sql` bootstrap scripts mounted at
  `/docker-entrypoint-initdb.d` for extensions or a read-only reporting role.
  They run **only** when the `pgdata` volume is first created.
- `backup/` — local dump/restore helpers (never committed data).

Schema changes are owned by Alembic in `backend/migrations/`, not by files here —
see `docs/architecture.md` §2 and the "Migrations" note in §8.
