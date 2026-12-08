"""APScheduler integration (single-process).

Jobs run in-process with the Flask app. This is safe only with one scheduler
process (Gunicorn -w 1 / no reloader). See docs/architecture.md §1.2.
"""

from __future__ import annotations

import atexit
import logging
import os
from typing import Any

from apscheduler.schedulers.background import BackgroundScheduler
from apscheduler.triggers.interval import IntervalTrigger
from sqlalchemy import select

from app.extensions import db
from app.models import MonitoredTarget

logger = logging.getLogger(__name__)

_scheduler: BackgroundScheduler | None = None
_app = None


def get_scheduler() -> BackgroundScheduler | None:
    return _scheduler


def _job_id(target_id: Any) -> str:
    return f"target:{target_id}"


def _run_check_job(target_id: str) -> None:
    """Scheduler entrypoint: run one check for a target."""
    global _app
    if _app is None:
        return
    with _app.app_context():
        try:
            # Re-fetch to ensure target still exists/enabled.
            target = db.session.get(MonitoredTarget, target_id)
            if target is None or not target.is_enabled:
                remove_target_job(target_id)
                db.session.rollback()
                return

            from app.services.checker import run_target_check

            run_target_check(target.id, commit=True)
        except Exception:
            db.session.rollback()
            logger.exception("Scheduled check failed for target_id=%s", target_id)


def init_scheduler(app) -> BackgroundScheduler | None:
    """Initialize and start scheduler once for the process."""
    global _scheduler, _app

    if not app.config.get("ENABLE_SCHEDULER", False):
        logger.info("Scheduler disabled (ENABLE_SCHEDULER is false).")
        return None
    if app.config.get("TESTING"):
        logger.info("Scheduler disabled in testing.")
        return None
    # Avoid double-start with Flask reloader (we don't use it, but defensive).
    if os.environ.get("WERKZEUG_RUN_MAIN") == "false":
        return None
    if _scheduler is not None and _scheduler.running:
        return _scheduler

    _app = app
    scheduler = BackgroundScheduler(daemon=True, timezone="UTC")
    _scheduler = scheduler

    with app.app_context():
        hydrate_jobs_from_db()

    scheduler.start()
    atexit.register(lambda: shutdown_scheduler(wait=False))
    logger.info("Scheduler started.")
    return scheduler


def shutdown_scheduler(wait: bool = False) -> None:
    global _scheduler
    if _scheduler is not None and _scheduler.running:
        _scheduler.shutdown(wait=wait)
        logger.info("Scheduler stopped.")
    _scheduler = None


def hydrate_jobs_from_db() -> int:
    """Load enabled targets and ensure jobs exist."""
    targets = db.session.scalars(
        select(MonitoredTarget).where(MonitoredTarget.is_enabled.is_(True))
    ).all()
    count = 0
    for target in targets:
        add_or_update_target_job(target)
        count += 1
    return count


def add_or_update_target_job(target: MonitoredTarget) -> None:
    """Create/update a scheduled job for an enabled target; remove if disabled."""
    if _scheduler is None:
        return
    job_id = _job_id(target.id)
    if not target.is_enabled:
        remove_target_job(target.id)
        return

    trigger = IntervalTrigger(seconds=int(target.check_interval_seconds))
    _scheduler.add_job(
        _run_check_job,
        trigger=trigger,
        id=job_id,
        args=[str(target.id)],
        replace_existing=True,
        max_instances=1,
        coalesce=True,
        misfire_grace_time=30,
    )


def remove_target_job(target_id: Any) -> None:
    if _scheduler is None:
        return
    job_id = _job_id(target_id)
    job = _scheduler.get_job(job_id)
    if job is not None:
        _scheduler.remove_job(job_id)


def pause_target_job(target_id: Any) -> None:
    if _scheduler is None:
        return
    job = _scheduler.get_job(_job_id(target_id))
    if job is not None:
        job.pause()


def resume_target_job(target: MonitoredTarget) -> None:
    if _scheduler is None:
        return
    job = _scheduler.get_job(_job_id(target.id))
    if job is None:
        add_or_update_target_job(target)
        return
    job.resume()


def run_target_now(target_id: Any) -> dict | None:
    """Manual trigger for a target check (used by tests/admin flows)."""
    from app.services.checker import run_target_check

    result = run_target_check(target_id, commit=True)
    if result is None:
        return None
    return {
        "id": result.id,
        "target_id": str(result.target_id),
        "is_up": result.is_up,
        "status_code": result.status_code,
        "outcome": result.outcome,
        "failure_reason": result.failure_reason,
        "checked_at": result.checked_at.isoformat() if result.checked_at else None,
    }
