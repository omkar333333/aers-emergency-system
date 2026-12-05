"""Initial schema with PostGIS geography points and 11 core tables.

Revision ID: 20261204_0001
Revises:
Create Date: 2026-12-04 14:45:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from app.models.models import GeographyPoint

revision: str = "20261204_0001"
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name == "postgresql":
        op.execute("CREATE EXTENSION IF NOT EXISTS postgis")

    op.create_table(
        "users",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("email", sa.String(255), nullable=False, unique=True),
        sa.Column("phone", sa.String(32), nullable=False, unique=True),
        sa.Column("full_name", sa.String(120), nullable=False),
        sa.Column("password_hash", sa.String(255), nullable=False),
        sa.Column("role", sa.String(20), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("location_consent_granted", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("location_consent_updated_at", sa.DateTime(timezone=True)),
        sa.Column("blood_group", sa.String(10)),
        sa.Column("medical_notes", sa.String(500)),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_users_email", "users", ["email"])
    op.create_index("ix_users_phone", "users", ["phone"])

    op.create_table(
        "emergency_contacts",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("user_id", sa.String(36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("name", sa.String(120), nullable=False),
        sa.Column("phone", sa.String(32), nullable=False),
        sa.Column("relationship", sa.String(60), nullable=False),
        sa.Column("priority", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("notify_on_sos", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_emergency_contacts_user_id", "emergency_contacts", ["user_id"])

    op.create_table(
        "responders",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("user_id", sa.String(36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False, unique=True),
        sa.Column("responder_type", sa.String(40), nullable=False),
        sa.Column("badge_or_license_no", sa.String(80), nullable=False),
        sa.Column("organization", sa.String(150), nullable=False),
        sa.Column("verification_status", sa.String(20), nullable=False),
        sa.Column("verified_by", sa.String(36), sa.ForeignKey("users.id")),
        sa.Column("verified_at", sa.DateTime(timezone=True)),
        sa.Column("availability_status", sa.String(20), nullable=False),
        sa.Column("current_latitude", sa.Float()),
        sa.Column("current_longitude", sa.Float()),
        sa.Column("current_location_geog", GeographyPoint()),
        sa.Column("last_location_at", sa.DateTime(timezone=True)),
        sa.Column("is_simulated", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_responders_verification_status", "responders", ["verification_status"])
    op.create_index("ix_responders_availability_status", "responders", ["availability_status"])
    if bind.dialect.name == "postgresql":
        op.execute("CREATE INDEX ix_responders_location_geog ON responders USING GIST (current_location_geog)")

    op.create_table(
        "incidents",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("reporter_id", sa.String(36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("idempotency_key", sa.String(128), nullable=False, unique=True),
        sa.Column("category", sa.String(32), nullable=False),
        sa.Column("user_selected_category", sa.String(32)),
        sa.Column("status", sa.String(32), nullable=False),
        sa.Column("severity", sa.String(20), nullable=False),
        sa.Column("title", sa.String(200), nullable=False),
        sa.Column("description", sa.Text()),
        sa.Column("latitude", sa.Float(), nullable=False),
        sa.Column("longitude", sa.Float(), nullable=False),
        sa.Column("location_geog", GeographyPoint(), nullable=False),
        sa.Column("accuracy_meters", sa.Float()),
        sa.Column("location_captured_at", sa.DateTime(timezone=True)),
        sa.Column("is_location_stale", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("is_low_accuracy", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("address_hint", sa.String(255)),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("sos_triggered_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("acknowledged_at", sa.DateTime(timezone=True)),
        sa.Column("resolved_at", sa.DateTime(timezone=True)),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_incidents_reporter_id", "incidents", ["reporter_id"])
    op.create_index("ix_incidents_idempotency_key", "incidents", ["idempotency_key"])
    op.create_index("ix_incidents_status", "incidents", ["status"])
    op.create_index("ix_incidents_category", "incidents", ["category"])
    op.create_index("ix_incidents_severity", "incidents", ["severity"])
    op.create_index("ix_incidents_created_at", "incidents", ["created_at"])
    if bind.dialect.name == "postgresql":
        op.execute("CREATE INDEX ix_incidents_location_geog ON incidents USING GIST (location_geog)")

    op.create_table(
        "incident_events",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("incident_id", sa.String(36), sa.ForeignKey("incidents.id", ondelete="CASCADE"), nullable=False),
        sa.Column("actor_id", sa.String(36), sa.ForeignKey("users.id")),
        sa.Column("event_type", sa.String(64), nullable=False),
        sa.Column("previous_status", sa.String(40)),
        sa.Column("new_status", sa.String(40)),
        sa.Column("details", sa.JSON()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_incident_events_incident_id", "incident_events", ["incident_id"])

    op.create_table(
        "dispatches",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("incident_id", sa.String(36), sa.ForeignKey("incidents.id", ondelete="CASCADE"), nullable=False),
        sa.Column("responder_id", sa.String(36), sa.ForeignKey("responders.id", ondelete="CASCADE"), nullable=False),
        sa.Column("status", sa.String(20), nullable=False),
        sa.Column("distance_meters", sa.Float(), nullable=False),
        sa.Column("eta_seconds", sa.Integer(), nullable=False),
        sa.Column("attempt_number", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("rejection_reason", sa.String(255)),
        sa.Column("offered_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("responded_at", sa.DateTime(timezone=True)),
        sa.Column("arrived_at", sa.DateTime(timezone=True)),
        sa.Column("completed_at", sa.DateTime(timezone=True)),
    )
    op.create_index("ix_dispatches_incident_id", "dispatches", ["incident_id"])
    op.create_index("ix_dispatches_responder_id", "dispatches", ["responder_id"])
    op.create_index("ix_dispatches_status", "dispatches", ["status"])

    op.create_table(
        "responder_locations",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("responder_id", sa.String(36), sa.ForeignKey("responders.id", ondelete="CASCADE"), nullable=False),
        sa.Column("incident_id", sa.String(36), sa.ForeignKey("incidents.id", ondelete="SET NULL")),
        sa.Column("latitude", sa.Float(), nullable=False),
        sa.Column("longitude", sa.Float(), nullable=False),
        sa.Column("location_geog", GeographyPoint(), nullable=False),
        sa.Column("accuracy_meters", sa.Float()),
        sa.Column("speed_mps", sa.Float()),
        sa.Column("heading_deg", sa.Float()),
        sa.Column("recorded_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True)),
    )
    op.create_index("ix_responder_locations_responder_id", "responder_locations", ["responder_id"])
    op.create_index("ix_responder_locations_incident_id", "responder_locations", ["incident_id"])
    op.create_index("ix_responder_locations_recorded_at", "responder_locations", ["recorded_at"])
    if bind.dialect.name == "postgresql":
        op.execute("CREATE INDEX ix_responder_locations_geog ON responder_locations USING GIST (location_geog)")

    op.create_table(
        "ml_predictions",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("incident_id", sa.String(36), sa.ForeignKey("incidents.id", ondelete="CASCADE"), nullable=False),
        sa.Column("predicted_category", sa.String(40), nullable=False),
        sa.Column("category_confidence", sa.Float(), nullable=False),
        sa.Column("predicted_severity", sa.String(20), nullable=False),
        sa.Column("severity_confidence", sa.Float(), nullable=False),
        sa.Column("predicted_eta_seconds", sa.Integer()),
        sa.Column("model_version", sa.String(64), nullable=False),
        sa.Column("is_advisory_only", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("explanation", sa.JSON()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_ml_predictions_incident_id", "ml_predictions", ["incident_id"])

    op.create_table(
        "notifications",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("user_id", sa.String(36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("incident_id", sa.String(36), sa.ForeignKey("incidents.id", ondelete="SET NULL")),
        sa.Column("channel", sa.String(24), nullable=False),
        sa.Column("status", sa.String(20), nullable=False),
        sa.Column("title", sa.String(200), nullable=False),
        sa.Column("body", sa.Text(), nullable=False),
        sa.Column("payload", sa.JSON()),
        sa.Column("error_message", sa.String(500)),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("sent_at", sa.DateTime(timezone=True)),
        sa.Column("read_at", sa.DateTime(timezone=True)),
    )
    op.create_index("ix_notifications_user_id", "notifications", ["user_id"])

    op.create_table(
        "device_tokens",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("user_id", sa.String(36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("token", sa.String(512), nullable=False, unique=True),
        sa.Column("platform", sa.String(20), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("last_seen_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_device_tokens_user_id", "device_tokens", ["user_id"])

    op.create_table(
        "audit_logs",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("actor_id", sa.String(36)),
        sa.Column("actor_role", sa.String(32)),
        sa.Column("action", sa.String(100), nullable=False),
        sa.Column("resource_type", sa.String(64), nullable=False),
        sa.Column("resource_id", sa.String(64)),
        sa.Column("ip_address", sa.String(64)),
        sa.Column("metadata_json", sa.JSON()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True)),
    )
    op.create_index("ix_audit_logs_actor_id", "audit_logs", ["actor_id"])
    op.create_index("ix_audit_logs_action", "audit_logs", ["action"])
    op.create_index("ix_audit_logs_created_at", "audit_logs", ["created_at"])


def downgrade() -> None:
    for table in [
        "audit_logs",
        "device_tokens",
        "notifications",
        "ml_predictions",
        "responder_locations",
        "dispatches",
        "incident_events",
        "incidents",
        "responders",
        "emergency_contacts",
        "users",
    ]:
        op.drop_table(table)
