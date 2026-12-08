"""Operational health endpoint.

Not versioned under /api/v1 — used by Docker healthchecks and uptime probes.
"""

from __future__ import annotations

from flask import Blueprint, jsonify
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.extensions import db

health_bp = Blueprint("health", __name__)


@health_bp.get("/healthz")
def healthz():
    try:
        db.session.execute(text("SELECT 1"))
        return jsonify({"status": "ok", "db": "ok"}), 200
    except SQLAlchemyError:
        db.session.rollback()
        return jsonify({"status": "error", "db": "unreachable"}), 503
