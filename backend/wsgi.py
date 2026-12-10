"""WSGI entry point for Gunicorn / local runs."""

from __future__ import annotations

import os

from app import create_app

app = create_app()

if __name__ == "__main__":
    # Development only. Do NOT use --reload: it would fork the scheduler.
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")))
