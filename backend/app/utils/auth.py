"""Authentication decorator / middleware helpers."""

from __future__ import annotations

from functools import wraps
from uuid import UUID

import jwt
from flask import g, jsonify, request

from app.extensions import db
from app.models import User
from app.utils.security import TokenError, decode_access_token


def _unauthorized(message: str = "Authentication is required."):
    return (
        jsonify({"status": "error", "message": message}),
        401,
    )


def _bearer_token() -> str | None:
    auth = request.headers.get("Authorization", "")
    if not auth:
        return None
    parts = auth.split()
    if len(parts) != 2 or parts[0].lower() != "bearer":
        return None
    token = parts[1].strip()
    return token or None


def jwt_required(view):
    """Protect a route with a Bearer JWT.

    On success, attaches the active User row to `g.current_user` and passes
    `current_user` as the first positional argument to the view.
    """

    @wraps(view)
    def wrapped(*args, **kwargs):
        token = _bearer_token()
        if not token:
            return _unauthorized("Missing or invalid Authorization header.")

        try:
            payload = decode_access_token(token)
        except jwt.ExpiredSignatureError:
            return _unauthorized("Token has expired.")
        except (jwt.InvalidTokenError, TokenError):
            return _unauthorized("Token is invalid.")

        try:
            user_id = UUID(payload["sub"])
        except (KeyError, ValueError):
            return _unauthorized("Token is invalid.")

        user = db.session.get(User, user_id)
        if user is None or not user.is_active:
            return _unauthorized("Account not found or inactive.")

        g.current_user = user
        return view(user, *args, **kwargs)

    return wrapped
