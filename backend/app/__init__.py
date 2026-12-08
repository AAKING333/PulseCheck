"""Flask application factory."""

from __future__ import annotations

from flask import Flask, jsonify

from app.config import Config
from app.extensions import db, migrate


def create_app(config_object: type[Config] | str = Config) -> Flask:
    app = Flask(__name__)
    app.config.from_object(config_object)

    # Fail fast on unsafe non-dev configuration.
    cfg = app.config
    if cfg.get("ENV") not in {"development", "testing"} and cfg.get("SECRET_KEY") in {
        "",
        "dev-insecure-secret-change-me",
        "replace-with-a-random-secret-at-least-32-bytes",
    }:
        raise RuntimeError(
            "SECRET_KEY is missing or still a placeholder. "
            "Set a random value (>= 32 bytes) before running outside development."
        )

    db.init_app(app)
    migrate.init_app(app, db)

    # Import models so Alembic's autogenerate sees the metadata.
    from app import models  # noqa: F401

    from app.routes.auth import auth_bp
    from app.routes.health import health_bp
    from app.routes.monitoring import monitoring_bp
    from app.routes.targets import targets_bp

    app.register_blueprint(health_bp)
    app.register_blueprint(auth_bp, url_prefix="/api/v1/auth")
    app.register_blueprint(targets_bp, url_prefix="/api/v1/targets")
    app.register_blueprint(monitoring_bp, url_prefix="/api/v1/targets")

    register_error_handlers(app)

    # Start scheduler only for real runtime (not tests, not migrations).
    from app.services.scheduler import init_scheduler

    init_scheduler(app)
    return app


def register_error_handlers(app: Flask) -> None:
    @app.errorhandler(400)
    def bad_request(_err):
        return jsonify({"status": "error", "message": "Bad request."}), 400

    @app.errorhandler(404)
    def not_found(_err):
        return (
            jsonify({"status": "error", "message": "The requested resource was not found."}),
            404,
        )

    @app.errorhandler(405)
    def method_not_allowed(_err):
        return jsonify({"status": "error", "message": "Method not allowed."}), 405

    @app.errorhandler(500)
    def internal_error(_err):
        return jsonify({"status": "error", "message": "An unexpected error occurred."}), 500
