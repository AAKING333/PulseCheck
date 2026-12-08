"""Incident state transitions.

Rules (Stage 2):
- DOWN check + no open incident  -> create incident
- UP check + open incident       -> resolve incident
- otherwise                      -> no incident row change

The DB enforces at most one open incident per target via a partial unique index.
"""

from __future__ import annotations

from datetime import datetime, timezone

from sqlalchemy import select

from app.extensions import db
from app.models import CheckResult, Incident, MonitoredTarget


def _now() -> datetime:
    return datetime.now(timezone.utc)


def apply_check_to_incidents(*, target: MonitoredTarget, check: CheckResult, now: datetime | None = None) -> Incident | None:
    """Apply a completed check to the incident state machine.

    Must be called inside an active DB transaction (the caller owns commit).
    """
    now = now or _now()

    # Lock the current open incident row for this target (if any) so a concurrent
    # worker cannot race the transition. In single-process mode this is defensive.
    open_incident = db.session.scalar(
        select(Incident)
        .where(Incident.target_id == target.id, Incident.resolved_at.is_(None))
        .with_for_update()
    )

    if not check.is_up:
        if open_incident is None:
            incident = Incident(
                target_id=target.id,
                started_at=check.checked_at,
                resolved_at=None,
                duration_seconds=None,
                cause=check.outcome or "http_error",
                last_error=check.failure_reason,
                opening_check_id=check.id,
            )
            db.session.add(incident)
            db.session.flush()
            return incident

        # Incident already open: keep it open, refresh last error context.
        open_incident.last_error = check.failure_reason or open_incident.last_error
        open_incident.updated_at = now
        db.session.flush()
        return open_incident

    # UP check: resolve open incident if present.
    if open_incident is not None:
        open_incident.resolved_at = check.checked_at
        delta = check.checked_at - open_incident.started_at
        open_incident.duration_seconds = max(0, int(delta.total_seconds()))
        open_incident.resolving_check_id = check.id
        open_incident.updated_at = now
        db.session.flush()
        return open_incident

    return None
