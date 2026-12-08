"""HTTP(S) check execution.

Runs a single bounded request against a monitored target and records the result.
This module owns no HTTP routing concerns.
"""

from __future__ import annotations

import time
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any

import requests

from app.extensions import db
from app.models import CheckResult, MonitoredTarget


@dataclass
class CheckOutcome:
    is_up: bool
    status_code: int | None
    response_time_ms: int | None
    outcome: str
    failure_reason: str | None


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _sanitize_reason(value: str | None, *, limit: int = 500) -> str | None:
    if not value:
        return None
    text = " ".join(str(value).split())
    return text[:limit] if len(text) > limit else text


def classify_exception(exc: Exception) -> tuple[str, str]:
    if isinstance(exc, requests.exceptions.Timeout):
        return "timeout", "Request timed out."
    if isinstance(exc, requests.exceptions.TooManyRedirects):
        return "redirect_error", "Too many redirects."
    if isinstance(exc, requests.exceptions.SSLError):
        return "tls_error", "TLS/SSL error."
    if isinstance(exc, requests.exceptions.ConnectionError):
        msg = str(exc).lower()
        if "name or service not known" in msg or "nodename nor servname" in msg or "getaddrinfo failed" in msg:
            return "dns_error", "DNS resolution failed."
        return "connection_error", "Connection error."
    if isinstance(exc, requests.exceptions.RequestException):
        return "connection_error", "HTTP request failed."
    return "internal_error", "Unexpected check error."


def execute_http_check(target: MonitoredTarget) -> CheckOutcome:
    """Perform one HTTP(S) check.

    Policy:
    - timeout is capped to the target timeout (default 5s) with a 3.05s connect cap
    - redirects followed (max 3)
    - 200-299 => UP; 4xx/5xx or network/timeout/DNS/TLS errors => DOWN
    """
    read_timeout = max(1, min(int(target.timeout_seconds or 5), 30))
    # 3.05s connect cap, read timeout bounded by configured/default timeout.
    timeout = (min(3.05, float(read_timeout)), float(read_timeout))
    started = time.monotonic()
    status_code: int | None = None

    try:
        session = requests.Session()
        session.max_redirects = 3
        response = session.request(
            method=target.method or "GET",
            url=target.url,
            timeout=timeout,
            allow_redirects=True,
            headers={"User-Agent": "PulseCheck/0.1 (+monitoring)"},
        )
        elapsed_ms = int((time.monotonic() - started) * 1000)
        status_code = int(response.status_code)

        if 200 <= status_code <= 299:
            return CheckOutcome(
                is_up=True,
                status_code=status_code,
                response_time_ms=elapsed_ms,
                outcome="up",
                failure_reason=None,
            )

        return CheckOutcome(
            is_up=False,
            status_code=status_code,
            response_time_ms=elapsed_ms,
            outcome="http_error",
            failure_reason=f"HTTP {status_code}",
        )
    except requests.exceptions.TooManyRedirects:
        elapsed_ms = int((time.monotonic() - started) * 1000)
        return CheckOutcome(
            is_up=False,
            status_code=status_code,
            response_time_ms=elapsed_ms,
            outcome="redirect_error",
            failure_reason="Too many redirects.",
        )
    except Exception as exc:  # noqa: BLE001 - classify into stable outcomes
        elapsed_ms = int((time.monotonic() - started) * 1000)
        outcome, reason = classify_exception(exc)
        # No reliable response timing when the failure prevented a response.
        if outcome in {"timeout", "dns_error", "connection_error", "tls_error"}:
            elapsed_ms = None
        return CheckOutcome(
            is_up=False,
            status_code=status_code,
            response_time_ms=elapsed_ms,
            outcome=outcome,
            failure_reason=_sanitize_reason(reason),
        )


def run_target_check(target_id, *, commit: bool = True) -> CheckResult | None:
    """Execute and persist a check for a target id.

    Returns the persisted CheckResult, or None if the target no longer exists.
    """
    target = db.session.get(MonitoredTarget, target_id)
    if target is None:
        return None

    checked_at = _now()
    outcome = execute_http_check(target)
    finished_at = _now()

    result = CheckResult(
        target_id=target.id,
        checked_at=checked_at,
        finished_at=finished_at,
        is_up=outcome.is_up,
        status_code=outcome.status_code,
        response_time_ms=outcome.response_time_ms,
        outcome=outcome.outcome,
        failure_reason=outcome.failure_reason,
    )
    db.session.add(result)
    db.session.flush()  # populate result.id for incident linkage

    # Local import avoids circular dependency at import time.
    from app.services.incident_engine import apply_check_to_incidents

    apply_check_to_incidents(target=target, check=result, now=finished_at)

    if commit:
        db.session.commit()
    else:
        db.session.flush()
    return result
