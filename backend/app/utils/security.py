"""Password hashing and JWT helpers.

Passwords are hashed with bcrypt. Tokens are signed HS256 JWTs carrying the
minimal claims required by the API (sub/iat/exp) and a type marker.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any
from uuid import UUID

import bcrypt
import jwt
from flask import current_app


class TokenError(ValueError):
    """Raised when a JWT is missing required claims or is otherwise unusable."""


def hash_password(password: str) -> str:
    """Hash a plaintext password with bcrypt (cost 12)."""
    password_bytes = password.encode("utf-8")
    salt = bcrypt.gensalt(rounds=12)
    return bcrypt.hashpw(password_bytes, salt).decode("utf-8")


def verify_password(password: str, password_hash: str) -> bool:
    """Return True when the plaintext password matches the stored hash."""
    if not password_hash:
        return False
    try:
        return bcrypt.checkpw(password.encode("utf-8"), password_hash.encode("utf-8"))
    except (ValueError, TypeError):
        return False


def generate_access_token(user_id: UUID | str, *, expires_in_seconds: int | None = None) -> str:
    """Issue a signed JWT access token for a user id.

    Claims: sub (user id), iat, exp, type="access".
    """
    secret = current_app.config["SECRET_KEY"]
    ttl = (
        int(expires_in_seconds)
        if expires_in_seconds is not None
        else int(current_app.config.get("ACCESS_TOKEN_TTL_SECONDS", 86400))
    )
    now = datetime.now(timezone.utc)
    payload: dict[str, Any] = {
        "sub": str(user_id),
        "iat": now,
        "exp": now + timedelta(seconds=ttl),
        "type": "access",
    }
    return jwt.encode(payload, secret, algorithm="HS256")


def decode_access_token(token: str) -> dict[str, Any]:
    """Decode and validate a JWT access token.

    Raises jwt exceptions (ExpiredSignatureError, InvalidTokenError, etc.) on
    failure. Raises TokenError when required claims are missing/invalid.
    """
    secret = current_app.config["SECRET_KEY"]
    payload = jwt.decode(
        token,
        secret,
        algorithms=["HS256"],
        options={"require": ["sub", "iat", "exp"]},
    )

    if payload.get("type") != "access":
        raise TokenError("Invalid token type.")
    sub = payload.get("sub")
    if not isinstance(sub, str) or not sub.strip():
        raise TokenError("Token subject is missing.")
    # Validate UUID shape early so callers get a clean error.
    try:
        UUID(sub)
    except ValueError as exc:
        raise TokenError("Token subject is invalid.") from exc

    return payload
