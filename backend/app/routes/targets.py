"""Monitored target CRUD routes (/api/v1/targets)."""

from __future__ import annotations

from uuid import UUID

from flask import Blueprint, g, jsonify, request
from sqlalchemy import desc, func, select
from sqlalchemy.exc import IntegrityError

from app.extensions import db
from app.models import CheckResult, MonitoredTarget, User
from app.services.scheduler import add_or_update_target_job, remove_target_job
from app.utils.auth import jwt_required

targets_bp = Blueprint("targets", __name__)


def _error(message: str, status: int = 400):
    return jsonify({"status": "error", "message": message}), status


def _fail(message: str, data: dict, status: int = 400):
    return jsonify({"status": "fail", "message": message, "data": data}), status


def _parse_uuid(value: str) -> UUID | None:
    try:
        return UUID(value)
    except (ValueError, TypeError):
        return None


def _normalize_url(raw: object) -> str:
    if not isinstance(raw, str):
        return ""
    return raw.strip()


def _validate_url(url: str) -> str | None:
    if not url:
        return "URL is required."
    lowered = url.lower()
    if not (lowered.startswith("http://") or lowered.startswith("https://")):
        return "URL must start with http:// or https://."
    # Basic host presence check.
    remainder = lowered.split("://", 1)[1]
    if not remainder or remainder.startswith("/"):
        return "URL must include a valid host."
    return None


def _coerce_int(value: object, field: str) -> tuple[int | None, str | None]:
    if isinstance(value, bool) or not isinstance(value, int):
        return None, f"{field} must be an integer."
    return value, None


def _validate_target_payload(body: dict, *, partial: bool) -> tuple[dict, dict[str, str]]:
    data: dict = {}
    errors: dict[str, str] = {}

    if not partial or "name" in body:
        name = body.get("name")
        if not isinstance(name, str) or not name.strip():
            errors["name"] = "Name is required."
        elif len(name.strip()) > 100:
            errors["name"] = "Name must be 100 characters or fewer."
        else:
            data["name"] = name.strip()

    if not partial or "url" in body:
        url = _normalize_url(body.get("url"))
        url_error = _validate_url(url)
        if url_error:
            errors["url"] = url_error
        else:
            data["url"] = url

    if not partial or "check_interval_seconds" in body:
        raw = body.get("check_interval_seconds", 300)
        value, err = _coerce_int(raw, "check_interval_seconds")
        if err:
            errors["check_interval_seconds"] = err
        elif value is None or value < 60 or value > 86400:
            errors["check_interval_seconds"] = "check_interval_seconds must be between 60 and 86400."
        else:
            data["check_interval_seconds"] = value

    if not partial or "timeout_seconds" in body:
        raw = body.get("timeout_seconds", 5)
        value, err = _coerce_int(raw, "timeout_seconds")
        if err:
            errors["timeout_seconds"] = err
        elif value is None or value < 1 or value > 30:
            errors["timeout_seconds"] = "timeout_seconds must be between 1 and 30."
        else:
            data["timeout_seconds"] = value

    if "is_enabled" in body:
        enabled = body.get("is_enabled")
        if not isinstance(enabled, bool):
            errors["is_enabled"] = "is_enabled must be a boolean."
        else:
            data["is_enabled"] = enabled
    elif not partial:
        data["is_enabled"] = True

    return data, errors


def _latest_check_payload(row) -> dict | None:
    if row is None:
        return None
    checked_at, is_up, status_code, response_time_ms, failure_reason = row
    if checked_at is None:
        return None
    return {
        "checked_at": checked_at.isoformat(),
        "is_up": is_up,
        "status_code": status_code,
        "response_time_ms": response_time_ms,
        "failure_reason": failure_reason,
    }


def _target_payload(target: MonitoredTarget, latest_check: dict | None = None) -> dict:
    return {
        "id": str(target.id),
        "name": target.name,
        "url": target.url,
        "is_enabled": target.is_enabled,
        "check_interval_seconds": target.check_interval_seconds,
        "timeout_seconds": target.timeout_seconds,
        "created_at": target.created_at.isoformat() if target.created_at else None,
        "updated_at": target.updated_at.isoformat() if target.updated_at else None,
        "latest_check": latest_check,
    }


def _latest_check_map(target_ids: list[UUID]) -> dict[UUID, dict]:
    if not target_ids:
        return {}

    # Latest check per target via DISTINCT ON (Postgres).
    latest = (
        select(
            CheckResult.target_id,
            CheckResult.checked_at,
            CheckResult.is_up,
            CheckResult.status_code,
            CheckResult.response_time_ms,
            CheckResult.failure_reason,
        )
        .where(CheckResult.target_id.in_(target_ids))
        .distinct(CheckResult.target_id)
        .order_by(CheckResult.target_id, desc(CheckResult.checked_at), desc(CheckResult.id))
        .subquery()
    )

    rows = db.session.execute(
        select(
            latest.c.target_id,
            latest.c.checked_at,
            latest.c.is_up,
            latest.c.status_code,
            latest.c.response_time_ms,
            latest.c.failure_reason,
        )
    ).all()

    out: dict[UUID, dict] = {}
    for row in rows:
        target_id = row[0]
        payload = _latest_check_payload(row[1:])
        if payload is not None:
            out[target_id] = payload
    return out


def _get_owned_target_or_404(target_id_raw: str, user: User) -> tuple[MonitoredTarget | None, tuple | None]:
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


@targets_bp.post("")
@jwt_required
def create_target(current_user: User):
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return _error("Request body must be a JSON object.", 400)

    data, errors = _validate_target_payload(body, partial=False)
    if errors:
        return _fail("Validation failed.", errors, 422)

    # Per-user, case-insensitive URL uniqueness.
    existing = db.session.scalar(
        select(MonitoredTarget.id).where(
            MonitoredTarget.user_id == current_user.id,
            func.lower(MonitoredTarget.url) == data["url"].lower(),
        )
    )
    if existing is not None:
        return _fail("Validation failed.", {"url": "This URL is already being monitored."}, 409)

    target = MonitoredTarget(user_id=current_user.id, **data)
    db.session.add(target)
    try:
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        # Race-safe fallback (unique index).
        return _fail("Validation failed.", {"url": "This URL is already being monitored."}, 409)

    add_or_update_target_job(target)
    return jsonify({"status": "success", "data": {"target": _target_payload(target, None)}}), 201


@targets_bp.get("")
@jwt_required
def list_targets(current_user: User):
    targets = db.session.scalars(
        select(MonitoredTarget)
        .where(MonitoredTarget.user_id == current_user.id)
        .order_by(desc(MonitoredTarget.created_at), desc(MonitoredTarget.id))
    ).all()

    latest_map = _latest_check_map([t.id for t in targets])
    payload = [_target_payload(t, latest_map.get(t.id)) for t in targets]
    return jsonify({"status": "success", "data": {"targets": payload}}), 200


@targets_bp.get("/<target_id>")
@jwt_required
def get_target(current_user: User, target_id: str):
    target, err = _get_owned_target_or_404(target_id, current_user)
    if err:
        return err

    latest_map = _latest_check_map([target.id])
    return (
        jsonify({"status": "success", "data": {"target": _target_payload(target, latest_map.get(target.id))}}),
        200,
    )


@targets_bp.put("/<target_id>")
@jwt_required
def update_target(current_user: User, target_id: str):
    target, err = _get_owned_target_or_404(target_id, current_user)
    if err:
        return err

    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return _error("Request body must be a JSON object.", 400)

    data, errors = _validate_target_payload(body, partial=True)
    if errors:
        return _fail("Validation failed.", errors, 422)
    if not data:
        return _fail("Validation failed.", {"body": "At least one field must be provided."}, 422)

    if "url" in data:
        conflict = db.session.scalar(
            select(MonitoredTarget.id).where(
                MonitoredTarget.user_id == current_user.id,
                func.lower(MonitoredTarget.url) == data["url"].lower(),
                MonitoredTarget.id != target.id,
            )
        )
        if conflict is not None:
            return _fail("Validation failed.", {"url": "This URL is already being monitored."}, 409)

    for field, value in data.items():
        setattr(target, field, value)

    try:
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        return _fail("Validation failed.", {"url": "This URL is already being monitored."}, 409)

    add_or_update_target_job(target)
    latest_map = _latest_check_map([target.id])
    return (
        jsonify({"status": "success", "data": {"target": _target_payload(target, latest_map.get(target.id))}}),
        200,
    )


@targets_bp.delete("/<target_id>")
@jwt_required
def delete_target(current_user: User, target_id: str):
    target, err = _get_owned_target_or_404(target_id, current_user)
    if err:
        return err

    target_id = target.id
    db.session.delete(target)
    db.session.commit()
    remove_target_job(target_id)
    return "", 204
