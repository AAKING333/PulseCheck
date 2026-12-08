"""Monitoring and metrics routes."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from uuid import UUID

from flask import Blueprint, jsonify, request
from sqlalchemy import desc, func, select

from app.extensions import db
from app.models import CheckResult, Incident, MonitoredTarget, User
from app.utils.auth import jwt_required

monitoring_bp = Blueprint("monitoring", __name__)


def _error(message: str, status: int = 400):
    return jsonify({"status": "error", "message": message}), status


def _parse_uuid(value: str) -> UUID | None:
    try:
        return UUID(value)
    except (ValueError, TypeError):
        return None


def _owned_target_or_404(target_id_raw: str, user: User):
    target_id = _parse_uuid(target_id_raw)
    if target_id is None:
        return None, _error("Target not found.", 404)
    target = db.session.scalar(
        select(MonitoredTarget).where(
            MonitoredTarget.id == target_id,
            MonitoredTarget.user_id == user.id,
        )
    )
    if target is None:
        return None, _error("Target not found.", 404)
    return target, None


def _serialize_check(row: CheckResult) -> dict:
    return {
        "id": row.id,
        "target_id": str(row.target_id),
        "checked_at": row.checked_at.isoformat() if row.checked_at else None,
        "finished_at": row.finished_at.isoformat() if row.finished_at else None,
        "is_up": row.is_up,
        "status_code": row.status_code,
        "response_time_ms": row.response_time_ms,
        "outcome": row.outcome,
        "failure_reason": row.failure_reason,
    }


def _serialize_incident(row: Incident) -> dict:
    return {
        "id": row.id,
        "target_id": str(row.target_id),
        "started_at": row.started_at.isoformat() if row.started_at else None,
        "resolved_at": row.resolved_at.isoformat() if row.resolved_at else None,
        "duration_seconds": row.duration_seconds,
        "cause": row.cause,
        "last_error": row.last_error,
        "opening_check_id": row.opening_check_id,
        "resolving_check_id": row.resolving_check_id,
        "is_open": row.resolved_at is None,
    }


@monitoring_bp.get("/<target_id>/checks")
@jwt_required
def list_checks(current_user: User, target_id: str):
    target, err = _owned_target_or_404(target_id, current_user)
    if err:
        return err

    try:
        page = max(1, int(request.args.get("page", 1)))
        per_page = min(100, max(1, int(request.args.get("per_page", 20))))
    except ValueError:
        return _error("page and per_page must be integers.", 400)

    base = select(CheckResult).where(CheckResult.target_id == target.id)
    total = db.session.scalar(select(func.count()).select_from(base.subquery())) or 0
    rows = db.session.scalars(
        base.order_by(desc(CheckResult.checked_at), desc(CheckResult.id))
        .offset((page - 1) * per_page)
        .limit(per_page)
    ).all()

    return (
        jsonify(
            {
                "status": "success",
                "data": {
                    "checks": [_serialize_check(r) for r in rows],
                    "pagination": {
                        "page": page,
                        "per_page": per_page,
                        "total": total,
                        "total_pages": (total + per_page - 1) // per_page,
                    },
                },
            }
        ),
        200,
    )


@monitoring_bp.get("/<target_id>/incidents")
@jwt_required
def list_incidents(current_user: User, target_id: str):
    target, err = _owned_target_or_404(target_id, current_user)
    if err:
        return err

    status = (request.args.get("status") or "all").lower()
    stmt = select(Incident).where(Incident.target_id == target.id)
    if status == "open":
        stmt = stmt.where(Incident.resolved_at.is_(None))
    elif status == "resolved":
        stmt = stmt.where(Incident.resolved_at.is_not(None))
    elif status != "all":
        return _error("status must be one of: open, resolved, all.", 400)

    rows = db.session.scalars(stmt.order_by(desc(Incident.started_at), desc(Incident.id))).all()
    return (
        jsonify({"status": "success", "data": {"incidents": [_serialize_incident(r) for r in rows]}}),
        200,
    )


def _uptime_for_window(target_id: UUID, since: datetime) -> dict:
    total = db.session.scalar(
        select(func.count()).select_from(CheckResult).where(
            CheckResult.target_id == target_id,
            CheckResult.checked_at >= since,
        )
    ) or 0
    successful = db.session.scalar(
        select(func.count()).select_from(CheckResult).where(
            CheckResult.target_id == target_id,
            CheckResult.checked_at >= since,
            CheckResult.is_up.is_(True),
        )
    ) or 0

    uptime_percent = None if total == 0 else round((successful / total) * 100, 2)
    return {
        "total_checks": total,
        "successful_checks": successful,
        "failed_checks": total - successful,
        "uptime_percent": uptime_percent,
    }


@monitoring_bp.get("/<target_id>/metrics")
@jwt_required
def target_metrics(current_user: User, target_id: str):
    target, err = _owned_target_or_404(target_id, current_user)
    if err:
        return err

    now = datetime.now(timezone.utc)
    windows = {
        "24h": now - timedelta(hours=24),
        "7d": now - timedelta(days=7),
        "30d": now - timedelta(days=30),
    }

    requested = (request.args.get("window") or "").lower().strip()
    if requested:
        if requested not in windows:
            return _error("window must be one of: 24h, 7d, 30d.", 400)
        metrics = {requested: _uptime_for_window(target.id, windows[requested])}
    else:
        metrics = {name: _uptime_for_window(target.id, since) for name, since in windows.items()}

    latest = db.session.scalar(
        select(CheckResult)
        .where(CheckResult.target_id == target.id)
        .order_by(desc(CheckResult.checked_at), desc(CheckResult.id))
        .limit(1)
    )
    open_incident = db.session.scalar(
        select(Incident).where(Incident.target_id == target.id, Incident.resolved_at.is_(None))
    )

    return (
        jsonify(
            {
                "status": "success",
                "data": {
                    "target_id": str(target.id),
                    "metrics": metrics,
                    "latest_check": _serialize_check(latest) if latest else None,
                    "has_open_incident": open_incident is not None,
                },
            }
        ),
        200,
    )


@monitoring_bp.post("/<target_id>/check")
@jwt_required
def trigger_check(current_user: User, target_id: str):
    """Manual check trigger (deterministic testing / admin use)."""
    target, err = _owned_target_or_404(target_id, current_user)
    if err:
        return err

    from app.services.checker import run_target_check

    result = run_target_check(target.id, commit=True)
    if result is None:
        return _error("Target not found.", 404)

    return jsonify({"status": "success", "data": {"check": _serialize_check(result)}}), 200
