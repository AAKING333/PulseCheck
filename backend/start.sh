#!/bin/sh
set -e

alembic upgrade head
exec gunicorn --workers 1 --threads 4 --bind "0.0.0.0:${PORT:-5000}" --access-logfile - --error-logfile - wsgi:app
