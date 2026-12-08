"""Authentication routes (/api/v1/auth)."""

from __future__ import annotations

import re

from flask import Blueprint, jsonify, request
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from app.extensions import db
from app.models import User
from app.utils.auth import jwt_required
from app.utils.security import generate_access_token, hash_password, verify_password

auth_bp = Blueprint("auth", __name__)

_EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def _error(message: str, status: int = 400, *, code: str = "bad_request", details=None):
    # `code`/`details` kept for internal call-site clarity; public envelope is consistent.
    return jsonify({"status": "error", "message": message}), status


def _fail(message: str, data: dict, status: int = 400):
    return jsonify({"status": "fail", "message": message, "data": data}), status


def _normalize_email(raw: object) -> str:
    if not isinstance(raw, str):
        return ""
    return raw.strip().lower()


def _validate_password(raw: object) -> tuple[str | None, str | None]:
    if not isinstance(raw, str) or not raw:
        return None, "Password is required."
    if len(raw) < 8:
        return None, "Password must be at least 8 characters long."
    # bcrypt truncates at 72 bytes; reject rather than silently weaken.
    if len(raw.encode("utf-8")) > 72:
        return None, "Password must be at most 72 bytes."
    return raw, None


def _user_payload(user: User) -> dict:
    return {
        "id": str(user.id),
        "email": user.email,
        "display_name": user.display_name,
        "created_at": user.created_at.isoformat() if user.created_at else None,
    }


@auth_bp.post("/register")
def register():
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return _error("Request body must be a JSON object.", 400)

    email = _normalize_email(body.get("email"))
    password, password_error = _validate_password(body.get("password"))
    display_name = body.get("display_name")

    field_errors: dict[str, str] = {}
    if not email:
        field_errors["email"] = "Email is required."
    elif len(email) > 254 or not _EMAIL_RE.match(email):
        field_errors["email"] = "Email must be a valid email address."

    if password_error:
        field_errors["password"] = password_error

    if display_name is not None:
        if not isinstance(display_name, str):
            field_errors["display_name"] = "Display name must be a string."
        else:
            display_name = display_name.strip() or None
            if display_name and len(display_name) > 100:
                field_errors["display_name"] = "Display name must be 100 characters or fewer."
    else:
        display_name = None

    if field_errors:
        return _fail("Validation failed.", field_errors, 422)

    existing = db.session.scalar(select(User).where(User.email == email))
    if existing is not None:
        return _error("An account with this email already exists.", 409, code="conflict")

    user = User(
        email=email,
        password_hash=hash_password(password),  # type: ignore[arg-type]
        display_name=display_name,
    )
    db.session.add(user)
    try:
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        # Race-safe fallback for the unique email constraint.
        return _error("An account with this email already exists.", 409, code="conflict")

    token = generate_access_token(user.id)
    return (
        jsonify(
            {
                "status": "success",
                "data": {"token": token, "user": _user_payload(user)},
            }
        ),
        201,
    )


@auth_bp.post("/login")
def login():
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        return _error("Request body must be a JSON object.", 400)

    email = _normalize_email(body.get("email"))
    password = body.get("password") if isinstance(body.get("password"), str) else ""

    if not email or not password:
        return _fail(
            "Validation failed.",
            {
                **({} if email else {"email": "Email is required."}),
                **({} if password else {"password": "Password is required."}),
            },
            422,
        )

    # Identical failure for unknown email vs bad password (no account enumeration).
    invalid = _error("Invalid email or password.", 401, code="unauthorized")
    user = db.session.scalar(select(User).where(User.email == email))
    if user is None or not user.is_active:
        return invalid
    if not verify_password(password, user.password_hash):
        return invalid

    token = generate_access_token(user.id)
    return (
        jsonify(
            {
                "status": "success",
                "data": {"token": token, "user": _user_payload(user)},
            }
        ),
        200,
    )


@auth_bp.get("/me")
@jwt_required
def me(current_user: User):
    return jsonify({"status": "success", "data": {"user": _user_payload(current_user)}}), 200
