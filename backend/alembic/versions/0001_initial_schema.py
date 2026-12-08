"""Initial schema: users, monitored_targets, check_results, incidents.

Revision ID: 0001_initial_schema
Revises:
Create Date: 2026-12-08 00:00:00
"""

from __future__ import annotations

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision = "0001_initial_schema"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "users",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("email", sa.String(length=254), nullable=False),
        sa.Column("password_hash", sa.Text(), nullable=False),
        sa.Column("display_name", sa.String(length=100), nullable=True),
        sa.Column("is_active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint("email = lower(email)", name="ck_users_email_lowercase"),
        sa.PrimaryKeyConstraint("id", name="pk_users"),
        sa.UniqueConstraint("email", name="uq_users_email"),
    )

    op.create_table(
        "monitored_targets",
        sa.Column("id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=100), nullable=False),
        sa.Column("url", sa.Text(), nullable=False),
        sa.Column("method", sa.String(length=4), server_default=sa.text("'GET'"), nullable=False),
        sa.Column("check_interval_seconds", sa.Integer(), server_default=sa.text("300"), nullable=False),
        sa.Column("timeout_seconds", sa.SmallInteger(), server_default=sa.text("5"), nullable=False),
        sa.Column("is_enabled", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint("length(trim(name)) > 0", name="ck_monitored_targets_name_not_blank"),
        sa.CheckConstraint("url ~* '^https?://'", name="ck_monitored_targets_url_http_scheme"),
        sa.CheckConstraint("method IN ('GET', 'HEAD')", name="ck_monitored_targets_method_allowed"),
        sa.CheckConstraint("check_interval_seconds BETWEEN 60 AND 86400", name="ck_monitored_targets_interval_range"),
        sa.CheckConstraint("timeout_seconds BETWEEN 1 AND 30", name="ck_monitored_targets_timeout_range"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], name="fk_monitored_targets_user_id_users", ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id", name="pk_monitored_targets"),
    )
    # Case-insensitive URL uniqueness per user (docs/architecture.md §2.3).
    op.create_index(
        "uq_monitored_targets_user_url",
        "monitored_targets",
        ["user_id", sa.text("lower(url)")],
        unique=True,
    )
    op.create_index("ix_monitored_targets_user_enabled", "monitored_targets", ["user_id", "is_enabled"], unique=False)
    op.create_index(
        "ix_monitored_targets_enabled",
        "monitored_targets",
        ["is_enabled"],
        unique=False,
        postgresql_where=sa.text("is_enabled = true"),
    )

    op.create_table(
        "check_results",
        sa.Column("id", sa.BigInteger(), sa.Identity(always=True), nullable=False),
        sa.Column("target_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("checked_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("finished_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("is_up", sa.Boolean(), nullable=False),
        sa.Column("status_code", sa.SmallInteger(), nullable=True),
        sa.Column("response_time_ms", sa.Integer(), nullable=True),
        sa.Column("outcome", sa.String(length=32), server_default=sa.text("'up'"), nullable=False),
        sa.Column("failure_reason", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint("finished_at >= checked_at", name="ck_check_results_finished_after_checked"),
        sa.CheckConstraint(
            "response_time_ms IS NULL OR response_time_ms >= 0",
            name="ck_check_results_response_time_non_negative",
        ),
        sa.CheckConstraint(
            "outcome IN ('up','http_error','timeout','dns_error','connection_error','tls_error','redirect_error','internal_error')",
            name="ck_check_results_outcome_allowed",
        ),
        sa.ForeignKeyConstraint(["target_id"], ["monitored_targets.id"], name="fk_check_results_target_id_monitored_targets", ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id", name="pk_check_results"),
    )
    op.create_index(
        "ix_check_results_target_checked_at",
        "check_results",
        ["target_id", sa.text("checked_at DESC"), sa.text("id DESC")],
        unique=False,
    )
    op.create_index(
        "ix_check_results_target_failures",
        "check_results",
        ["target_id"],
        unique=False,
        postgresql_where=sa.text("is_up = false"),
    )

    op.create_table(
        "incidents",
        sa.Column("id", sa.BigInteger(), sa.Identity(always=True), nullable=False),
        sa.Column("target_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("resolved_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("duration_seconds", sa.Integer(), nullable=True),
        sa.Column("cause", sa.String(length=32), nullable=False),
        sa.Column("last_error", sa.Text(), nullable=True),
        sa.Column("opening_check_id", sa.BigInteger(), nullable=True),
        sa.Column("resolving_check_id", sa.BigInteger(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.CheckConstraint(
            "resolved_at IS NULL OR resolved_at >= started_at",
            name="ck_incidents_resolved_after_started",
        ),
        sa.CheckConstraint(
            "duration_seconds IS NULL OR duration_seconds >= 0",
            name="ck_incidents_duration_non_negative",
        ),
        sa.ForeignKeyConstraint(["target_id"], ["monitored_targets.id"], name="fk_incidents_target_id_monitored_targets", ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["opening_check_id"], ["check_results.id"], name="fk_incidents_opening_check_id_check_results", ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["resolving_check_id"], ["check_results.id"], name="fk_incidents_resolving_check_id_check_results", ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id", name="pk_incidents"),
    )
    # Partial unique index: at most one OPEN incident per target.
    op.create_index(
        "ix_incidents_one_open_per_target",
        "incidents",
        ["target_id"],
        unique=True,
        postgresql_where=sa.text("resolved_at IS NULL"),
    )
    op.create_index(
        "ix_incidents_target_started_at",
        "incidents",
        ["target_id", sa.text("started_at DESC")],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_incidents_target_started_at", table_name="incidents")
    op.drop_index("ix_incidents_one_open_per_target", table_name="incidents")
    op.drop_table("incidents")

    op.drop_index("ix_check_results_target_failures", table_name="check_results")
    op.drop_index("ix_check_results_target_checked_at", table_name="check_results")
    op.drop_table("check_results")

    op.drop_index("ix_monitored_targets_enabled", table_name="monitored_targets")
    op.drop_index("ix_monitored_targets_user_enabled", table_name="monitored_targets")
    op.drop_table("monitored_targets")

    op.drop_table("users")




