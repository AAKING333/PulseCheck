"""SQLAlchemy 2.0 ORM models.

The four core tables are fixed for the MVP (see docs/architecture.md §2):
  - users
  - monitored_targets
  - check_results
  - incidents

Schema changes are made via Alembic migrations, not by mutating this file alone.
"""

from __future__ import annotations

import uuid
from datetime import datetime, timezone

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Integer,
    SmallInteger,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.extensions import db


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class User(db.Model):
    __tablename__ = "users"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, default=uuid.uuid4
    )
    email: Mapped[str] = mapped_column(String(254), nullable=False, unique=True)
    password_hash: Mapped[str] = mapped_column(Text, nullable=False)
    display_name: Mapped[str | None] = mapped_column(String(100), nullable=True)
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, server_default=text("now()")
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        default=utcnow,
        onupdate=utcnow,
        server_default=text("now()"),
    )

    monitored_targets: Mapped[list["MonitoredTarget"]] = relationship(
        back_populates="user",
        cascade="all, delete-orphan",
        passive_deletes=True,
    )

    __table_args__ = (
        CheckConstraint("email = lower(email)", name="email_lowercase"),
    )

    def __repr__(self) -> str:  # pragma: no cover
        return f"<User {self.id} {self.email!r}>"


class MonitoredTarget(db.Model):
    __tablename__ = "monitored_targets"

    id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, default=uuid.uuid4
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    name: Mapped[str] = mapped_column(String(100), nullable=False)
    url: Mapped[str] = mapped_column(Text, nullable=False)
    method: Mapped[str] = mapped_column(
        String(4), nullable=False, default="GET", server_default=text("'GET'")
    )
    check_interval_seconds: Mapped[int] = mapped_column(
        Integer, nullable=False, default=300, server_default=text("300")
    )
    timeout_seconds: Mapped[int] = mapped_column(
        SmallInteger, nullable=False, default=5, server_default=text("5")
    )
    is_enabled: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default=text("true")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, server_default=text("now()")
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        default=utcnow,
        onupdate=utcnow,
        server_default=text("now()"),
    )

    user: Mapped["User"] = relationship(back_populates="monitored_targets")
    check_results: Mapped[list["CheckResult"]] = relationship(
        back_populates="target",
        cascade="all, delete-orphan",
        passive_deletes=True,
    )
    incidents: Mapped[list["Incident"]] = relationship(
        back_populates="target",
        cascade="all, delete-orphan",
        passive_deletes=True,
        foreign_keys="Incident.target_id",
    )

    __table_args__ = (
        # Case-insensitive URL uniqueness per user (architecture.md §2.3).
        Index("uq_monitored_targets_user_url", "user_id", text("lower(url)"), unique=True),
        CheckConstraint("length(trim(name)) > 0", name="name_not_blank"),
        CheckConstraint("url ~* '^https?://'", name="url_http_scheme"),
        CheckConstraint("method IN ('GET', 'HEAD')", name="method_allowed"),
        CheckConstraint(
            "check_interval_seconds BETWEEN 60 AND 86400",
            name="interval_range",
        ),
        CheckConstraint("timeout_seconds BETWEEN 1 AND 30", name="timeout_range"),
        Index("ix_monitored_targets_user_enabled", "user_id", "is_enabled"),
        Index(
            "ix_monitored_targets_enabled",
            "is_enabled",
            postgresql_where=text("is_enabled = true"),
        ),
    )

    def __repr__(self) -> str:  # pragma: no cover
        return f"<MonitoredTarget {self.id} {self.url!r}>"


class CheckResult(db.Model):
    __tablename__ = "check_results"

    id: Mapped[int] = mapped_column(BigInteger, Identity(always=True), primary_key=True)
    target_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("monitored_targets.id", ondelete="CASCADE"),
        nullable=False,
    )
    checked_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    finished_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )
    is_up: Mapped[bool] = mapped_column(Boolean, nullable=False)
    status_code: Mapped[int | None] = mapped_column(SmallInteger, nullable=True)
    response_time_ms: Mapped[int | None] = mapped_column(Integer, nullable=True)
    outcome: Mapped[str] = mapped_column(
        String(32), nullable=False, server_default=text("'up'")
    )
    # Named failure_reason per Stage 1 spec; stores sanitized error detail.
    failure_reason: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, server_default=text("now()")
    )

    target: Mapped["MonitoredTarget"] = relationship(back_populates="check_results")

    __table_args__ = (
        CheckConstraint("finished_at >= checked_at", name="finished_after_checked"),
        CheckConstraint(
            "response_time_ms IS NULL OR response_time_ms >= 0",
            name="response_time_non_negative",
        ),
        CheckConstraint(
            "outcome IN ('up','http_error','timeout','dns_error',"
            "'connection_error','tls_error','redirect_error','internal_error')",
            name="outcome_allowed",
        ),
        Index(
            "ix_check_results_target_checked_at",
            "target_id",
            text("checked_at DESC"),
            text("id DESC"),
        ),
        Index(
            "ix_check_results_target_failures",
            "target_id",
            postgresql_where=text("is_up = false"),
        ),
    )

    def __repr__(self) -> str:  # pragma: no cover
        return f"<CheckResult {self.id} target={self.target_id} up={self.is_up}>"


class Incident(db.Model):
    __tablename__ = "incidents"

    id: Mapped[int] = mapped_column(BigInteger, Identity(always=True), primary_key=True)
    target_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("monitored_targets.id", ondelete="CASCADE"),
        nullable=False,
    )
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    resolved_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    duration_seconds: Mapped[int | None] = mapped_column(Integer, nullable=True)
    cause: Mapped[str] = mapped_column(String(32), nullable=False)
    last_error: Mapped[str | None] = mapped_column(Text, nullable=True)
    opening_check_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("check_results.id", ondelete="SET NULL"),
        nullable=True,
    )
    resolving_check_id: Mapped[int | None] = mapped_column(
        BigInteger,
        ForeignKey("check_results.id", ondelete="SET NULL"),
        nullable=True,
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, server_default=text("now()")
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        default=utcnow,
        onupdate=utcnow,
        server_default=text("now()"),
    )

    target: Mapped["MonitoredTarget"] = relationship(
        back_populates="incidents", foreign_keys=[target_id]
    )
    opening_check: Mapped["CheckResult | None"] = relationship(foreign_keys=[opening_check_id])
    resolving_check: Mapped["CheckResult | None"] = relationship(
        foreign_keys=[resolving_check_id]
    )

    __table_args__ = (
        CheckConstraint(
            "resolved_at IS NULL OR resolved_at >= started_at",
            name="resolved_after_started",
        ),
        CheckConstraint(
            "duration_seconds IS NULL OR duration_seconds >= 0",
            name="duration_non_negative",
        ),
        # At most one open incident per target — enforced by the database.
        Index(
            "ix_incidents_one_open_per_target",
            "target_id",
            unique=True,
            postgresql_where=text("resolved_at IS NULL"),
        ),
        Index("ix_incidents_target_started_at", "target_id", text("started_at DESC")),
    )

    def __repr__(self) -> str:  # pragma: no cover
        state = "open" if self.resolved_at is None else "resolved"
        return f"<Incident {self.id} target={self.target_id} {state}>"
