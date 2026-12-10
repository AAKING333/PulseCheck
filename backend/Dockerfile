# PulseCheck backend - development/production container.
# One Gunicorn worker by contract: the APScheduler loop must run exactly once
# (docs/architecture.md A1.2). Concurrency is provided by threads.

FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

# Dependencies first, so application edits do not invalidate this layer.
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY . .
RUN chmod +x /app/start.sh

EXPOSE 5000

# --no-reload equivalent: no reloader, therefore no forked scheduler.
# PORT is provided by some hosts (e.g. Render); default 5000 for local/dev.
CMD ["sh", "/app/start.sh"]
