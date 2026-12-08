"""Stage 2 end-to-end verification script.

Runs against a live PulseCheck backend at BASE_URL (default http://localhost:5000).
It uses only stdlib + requests (available in backend image / common locally).

Checks:
- register/login
- create healthy + failing targets
- manual check execution
- check_results persisted
- incident opened for failing target only
- checks/incidents/metrics endpoints return 200
- failing target becomes healthy -> incident resolves
"""

from __future__ import annotations

import json
import os
import sys
import time
import uuid
from urllib.request import Request, urlopen
from urllib.error import HTTPError

BASE_URL = os.environ.get("PULSECHECK_BASE_URL", "http://localhost:5000")


def http(method: str, path: str, token: str | None = None, payload: dict | None = None):
    url = BASE_URL.rstrip("/") + path
    data = None
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
    req = Request(url, data=data, headers=headers, method=method)
    try:
        with urlopen(req, timeout=20) as resp:
            body = resp.read().decode("utf-8")
            return resp.status, json.loads(body) if body else None
    except HTTPError as e:
        body = e.read().decode("utf-8")
        try:
            parsed = json.loads(body) if body else None
        except Exception:
            parsed = {"raw": body}
        return e.code, parsed


def assert_true(cond: bool, msg: str):
    if not cond:
        raise AssertionError(msg)


def main() -> int:
    results = []

    def ok(name: str, detail=""):
        results.append(("PASS", name, detail))
        print(f"[PASS] {name} {detail}")

    def bad(name: str, detail=""):
        results.append(("FAIL", name, detail))
        print(f"[FAIL] {name} {detail}")

    email = f"stage2_{uuid.uuid4().hex[:8]}@example.com"
    password = "correct-horse-123"

    # register
    status, body = http("POST", "/api/v1/auth/register", payload={"email": email, "password": password, "display_name": "Stage2"})
    assert_true(status == 201, f"register expected 201 got {status}: {body}")
    token = body["data"]["token"]
    ok("register", f"status={status}")

    # login
    status, body = http("POST", "/api/v1/auth/login", payload={"email": email, "password": password})
    assert_true(status == 200 and body["data"]["token"], f"login failed {status}: {body}")
    token = body["data"]["token"]
    ok("login", f"status={status}")

    # create healthy + failing targets
    status, healthy = http("POST", "/api/v1/targets", token, {
        "name": "Healthy Example",
        "url": "https://example.com",
        "check_interval_seconds": 60,
        "timeout_seconds": 5,
    })
    assert_true(status == 201, f"create healthy failed {status}: {healthy}")
    healthy_id = healthy["data"]["target"]["id"]
    ok("create healthy target", healthy_id)

    status, failing = http("POST", "/api/v1/targets", token, {
        "name": "Failing Status",
        "url": "https://httpbin.org/status/500",
        "check_interval_seconds": 60,
        "timeout_seconds": 5,
    })
    assert_true(status == 201, f"create failing failed {status}: {failing}")
    failing_id = failing["data"]["target"]["id"]
    ok("create failing target", failing_id)

    # manual checks (deterministic)
    status, hcheck = http("POST", f"/api/v1/targets/{healthy_id}/check", token)
    assert_true(status == 200, f"manual healthy check failed {status}: {hcheck}")
    assert_true(hcheck["data"]["check"]["is_up"] is True, f"healthy check not up: {hcheck}")
    ok("manual healthy check", f"status_code={hcheck['data']['check']['status_code']}")

    status, fcheck = http("POST", f"/api/v1/targets/{failing_id}/check", token)
    assert_true(status == 200, f"manual failing check failed {status}: {fcheck}")
    assert_true(fcheck["data"]["check"]["is_up"] is False, f"failing check unexpectedly up: {fcheck}")
    ok("manual failing check", f"status_code={fcheck['data']['check']['status_code']} outcome={fcheck['data']['check']['outcome']}")

    # list checks
    status, checks = http("GET", f"/api/v1/targets/{failing_id}/checks?page=1&per_page=10", token)
    assert_true(status == 200, f"checks endpoint failed {status}: {checks}")
    assert_true(checks["data"]["pagination"]["total"] >= 1, f"no checks stored: {checks}")
    ok("checks endpoint", f"total={checks['data']['pagination']['total']}")

    # incidents
    status, incidents = http("GET", f"/api/v1/targets/{failing_id}/incidents?status=all", token)
    assert_true(status == 200, f"incidents endpoint failed {status}: {incidents}")
    incident_rows = incidents["data"]["incidents"]
    assert_true(len(incident_rows) >= 1, f"no incident for failing target: {incidents}")
    open_incident = next((i for i in incident_rows if i["is_open"]), None)
    assert_true(open_incident is not None, f"no open incident: {incidents}")
    ok("incident opened for failing target", f"incident_id={open_incident['id']}")

    status, healthy_inc = http("GET", f"/api/v1/targets/{healthy_id}/incidents?status=all", token)
    assert_true(status == 200 and len(healthy_inc["data"]["incidents"]) == 0, f"healthy target should have no incidents: {healthy_inc}")
    ok("healthy target has no incidents")

    # metrics
    status, metrics = http("GET", f"/api/v1/targets/{failing_id}/metrics", token)
    assert_true(status == 200, f"metrics endpoint failed {status}: {metrics}")
    m24 = metrics["data"]["metrics"]["24h"]
    assert_true(m24["total_checks"] >= 1, f"metrics missing checks: {metrics}")
    assert_true(m24["uptime_percent"] is not None, f"uptime percent null unexpectedly: {metrics}")
    ok("metrics endpoint", f"24h uptime={m24['uptime_percent']} total={m24['total_checks']}")

    # resolve incident by making failing target healthy and checking again
    status, updated = http("PUT", f"/api/v1/targets/{failing_id}", token, {
        "url": "https://example.org",
        "name": "Recovered Target"
    })
    assert_true(status == 200, f"update target failed {status}: {updated}")
    ok("update failing target to healthy URL")

    status, rcheck = http("POST", f"/api/v1/targets/{failing_id}/check", token)
    assert_true(status == 200 and rcheck["data"]["check"]["is_up"] is True, f"recovery check failed: {status} {rcheck}")
    ok("recovery check is UP", f"status_code={rcheck['data']['check']['status_code']}")

    status, incidents2 = http("GET", f"/api/v1/targets/{failing_id}/incidents?status=all", token)
    assert_true(status == 200, f"incidents after recovery failed {status}: {incidents2}")
    rows2 = incidents2["data"]["incidents"]
    resolved = next((i for i in rows2 if i["id"] == open_incident["id"]), None)
    assert_true(resolved is not None, f"original incident missing: {incidents2}")
    assert_true(resolved["is_open"] is False, f"incident not resolved: {resolved}")
    assert_true(resolved["resolved_at"] is not None, f"resolved_at missing: {resolved}")
    assert_true(resolved["duration_seconds"] is not None and resolved["duration_seconds"] >= 0, f"duration_seconds invalid: {resolved}")
    ok("incident resolved", f"duration_seconds={resolved['duration_seconds']}")

    passed = sum(1 for s, _, _ in results if s == "PASS")
    failed = sum(1 for s, _, _ in results if s == "FAIL")
    print(f"\nRESULT: {passed} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"[FATAL] {exc}")
        raise
