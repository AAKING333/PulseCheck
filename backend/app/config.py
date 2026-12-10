"""Environment-driven configuration.

Every runtime parameter is read from the environment. `.env` is loaded for local
development (it is gitignored); in Docker the environment is injected by Compose.
"""

from __future__ import annotations

import os
from pathlib import Path

from dotenv import load_dotenv

# Load backend/.env or repo-root/.env when present; real env vars always win.
_BASE_DIR = Path(__file__).resolve().parents[1]  # backend/
load_dotenv(_BASE_DIR / ".env")
load_dotenv(_BASE_DIR.parent / ".env")


def _env_bool(name: str, default: bool) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() in {"1", "true", "yes", "on"}


def _normalize_database_url(raw: str) -> str:
    # Render/Heroku-style URLs may use postgres://; SQLAlchemy + psycopg expects postgresql+psycopg://
    if raw.startswith("postgres://"):
        return "postgresql+psycopg://" + raw[len("postgres://") :]
    if raw.startswith("postgresql://") and "+" not in raw.split("://", 1)[0]:
        return "postgresql+psycopg://" + raw[len("postgresql://") :]
    return raw


class Config:
    """Base configuration. Values are safe local-dev defaults unless overridden."""

    # Flask
    SECRET_KEY = os.getenv("SECRET_KEY", "dev-insecure-secret-change-me")
    ENV = os.getenv("FLASK_ENV", "development")
    DEBUG = _env_bool("FLASK_DEBUG", default=(os.getenv("FLASK_ENV") == "development"))
    TESTING = False

    # Database
    SQLALCHEMY_DATABASE_URI = _normalize_database_url(
        os.getenv(
            "DATABASE_URL",
            "postgresql+psycopg://pulsecheck:pulsecheck_dev_pw@localhost:5432/pulsecheck",
        )
    )
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    SQLALCHEMY_ENGINE_OPTIONS = {
        "pool_pre_ping": True,
        "pool_size": int(os.getenv("DB_POOL_SIZE", "5")),
        "max_overflow": int(os.getenv("DB_MAX_OVERFLOW", "5")),
        "pool_timeout": int(os.getenv("DB_POOL_TIMEOUT", "30")),
    }

    # Auth / app
    ACCESS_TOKEN_TTL_SECONDS = int(os.getenv("ACCESS_TOKEN_TTL_SECONDS", "86400"))
    ENABLE_SCHEDULER = _env_bool("ENABLE_SCHEDULER", default=False)
    CHECK_RETENTION_DAYS = int(os.getenv("CHECK_RETENTION_DAYS", "90"))
    CORS_ALLOWED_ORIGINS = [
        o.strip()
        for o in os.getenv("CORS_ALLOWED_ORIGINS", "").split(",")
        if o.strip()
    ]

    # Guard: never run a non-dev server with the known placeholder secret.
    @staticmethod
    def validate_runtime() -> None:
        env = os.getenv("FLASK_ENV", "development")
        key = os.getenv("SECRET_KEY", "")
        if env not in {"development", "testing"} and key in {
            "",
            "dev-insecure-secret-change-me",
            "replace-with-a-random-secret-at-least-32-bytes",
        }:
            raise RuntimeError(
                "SECRET_KEY is missing or still a placeholder. "
                "Set a random value (>= 32 bytes) before running outside development."
            )


class TestConfig(Config):
    TESTING = True
    DEBUG = False
    SQLALCHEMY_DATABASE_URI = _normalize_database_url(
        os.getenv(
            "TEST_DATABASE_URL",
            "postgresql+psycopg://pulsecheck:pulsecheck_dev_pw@localhost:5432/pulsecheck_test",
        )
    )
    ENABLE_SCHEDULER = False
