from datetime import datetime, timezone
from typing import Any, Optional
import uuid

from geoalchemy2 import Geography
from sqlalchemy import (
    JSON,
    Boolean,
    DateTime,
    Enum as SAEnum,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    TypeDecorator,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.enums import (
    DispatchStatus,
    EmergencyCategory,
    IncidentStatus,
    NotificationChannel,
    NotificationStatus,
    ResponderStatus,
    SeverityLevel,
    UserRole,
    VerificationStatus,
)


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def new_uuid() -> str:
    return str(uuid.uuid4())


def make_wkt_point(latitude: float, longitude: float) -> str:
    """Create EWKT point string (lon lat) in WGS84 SRID 4326."""
    return f"SRID=4326;POINT({longitude} {latitude})"


class GeographyPoint(TypeDecorator):
    """Portable PostGIS GEOGRAPHY(POINT, 4326) column with TEXT fallback for SQLite unit tests."""

    impl = Text
    cache_ok = True

    def load_dialect_impl(self, dialect):
        if dialect.name == "postgresql":
            return dialect.type_descriptor(
                Geography(geometry_type="POINT", srid=4326, spatial_index=False)
            )
        return dialect.type_descriptor(Text())

    def process_bind_param(self, value: Any, dialect):
        if value is None:
            return None
        return str(value)

    def process_result_value(self, value: Any, dialect):
        if value is None:
            return None
        return str(value)


class User(Base):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    email: Mapped[str] = mapped_column(String(255), unique=True, nullable=False, index=True)
    phone: Mapped[str] = mapped_column(String(32), unique=True, nullable=False, index=True)
    full_name: Mapped[str] = mapped_column(String(120), nullable=False)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    role: Mapped[UserRole] = mapped_column(
        SAEnum(UserRole, name="user_role", native_enum=False),
        nullable=False,
        default=UserRole.USER,
    )
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    location_consent_granted: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    location_consent_updated_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    blood_group: Mapped[Optional[str]] = mapped_column(String(10))
    medical_notes: Mapped[Optional[str]] = mapped_column(String(500))
    profile_image_url: Mapped[Optional[str]] = mapped_column(String(512))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, onupdate=utcnow
    )

    emergency_contacts: Mapped[list["EmergencyContact"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    responder_profile: Mapped[Optional["Responder"]] = relationship(
        back_populates="user", uselist=False, foreign_keys="Responder.user_id"
    )
    incidents: Mapped[list["Incident"]] = relationship(
        back_populates="reporter", foreign_keys="Incident.reporter_id"
    )
    device_tokens: Mapped[list["DeviceToken"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    notifications: Mapped[list["Notification"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )


class EmergencyContact(Base):
    __tablename__ = "emergency_contacts"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    phone: Mapped[str] = mapped_column(String(32), nullable=False)
    relationship_label: Mapped[str] = mapped_column("relationship", String(60), nullable=False)
    priority: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    notify_on_sos: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)

    user: Mapped["User"] = relationship(back_populates="emergency_contacts")


class Responder(Base):
    __tablename__ = "responders"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False
    )
    responder_type: Mapped[str] = mapped_column(String(40), nullable=False, default="ambulance")
    badge_or_license_no: Mapped[str] = mapped_column(String(80), nullable=False)
    organization: Mapped[str] = mapped_column(String(150), nullable=False)
    verification_status: Mapped[VerificationStatus] = mapped_column(
        SAEnum(VerificationStatus, name="verification_status", native_enum=False),
        nullable=False,
        default=VerificationStatus.PENDING,
        index=True,
    )
    verified_by: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("users.id"))
    verified_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    availability_status: Mapped[ResponderStatus] = mapped_column(
        SAEnum(ResponderStatus, name="responder_status", native_enum=False),
        nullable=False,
        default=ResponderStatus.OFFLINE,
        index=True,
    )
    current_latitude: Mapped[Optional[float]] = mapped_column(Float)
    current_longitude: Mapped[Optional[float]] = mapped_column(Float)
    current_location_geog: Mapped[Optional[str]] = mapped_column(GeographyPoint)
    last_location_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    is_simulated: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, onupdate=utcnow
    )

    user: Mapped["User"] = relationship(back_populates="responder_profile", foreign_keys=[user_id])
    dispatches: Mapped[list["Dispatch"]] = relationship(back_populates="responder")
    location_history: Mapped[list["ResponderLocation"]] = relationship(
        back_populates="responder", cascade="all, delete-orphan"
    )

    __table_args__ = (
        Index("ix_responders_location_geog", "current_location_geog", postgresql_using="gist"),
    )


class Incident(Base):
    __tablename__ = "incidents"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    reporter_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    idempotency_key: Mapped[str] = mapped_column(String(128), unique=True, nullable=False, index=True)
    category: Mapped[EmergencyCategory] = mapped_column(
        SAEnum(EmergencyCategory, name="emergency_category", native_enum=False),
        nullable=False,
        default=EmergencyCategory.OTHER,
        index=True,
    )
    user_selected_category: Mapped[Optional[EmergencyCategory]] = mapped_column(
        SAEnum(EmergencyCategory, name="emergency_category", native_enum=False)
    )
    status: Mapped[IncidentStatus] = mapped_column(
        SAEnum(IncidentStatus, name="incident_status", native_enum=False),
        nullable=False,
        default=IncidentStatus.REPORTED,
        index=True,
    )
    severity: Mapped[SeverityLevel] = mapped_column(
        SAEnum(SeverityLevel, name="severity_level", native_enum=False),
        nullable=False,
        default=SeverityLevel.HIGH,
        index=True,
    )
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[Optional[str]] = mapped_column(Text)
    latitude: Mapped[float] = mapped_column(Float, nullable=False)
    longitude: Mapped[float] = mapped_column(Float, nullable=False)
    location_geog: Mapped[str] = mapped_column(GeographyPoint, nullable=False)
    accuracy_meters: Mapped[Optional[float]] = mapped_column(Float)
    location_captured_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    is_location_stale: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    is_low_accuracy: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    address_hint: Mapped[Optional[str]] = mapped_column(String(255))
    is_demo: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    sos_triggered_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)
    acknowledged_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    resolved_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, index=True
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, onupdate=utcnow
    )

    reporter: Mapped["User"] = relationship(back_populates="incidents", foreign_keys=[reporter_id])
    events: Mapped[list["IncidentEvent"]] = relationship(
        back_populates="incident", cascade="all, delete-orphan", order_by="IncidentEvent.created_at"
    )
    dispatches: Mapped[list["Dispatch"]] = relationship(
        back_populates="incident", cascade="all, delete-orphan"
    )
    ml_predictions: Mapped[list["MLPrediction"]] = relationship(
        back_populates="incident", cascade="all, delete-orphan"
    )

    __table_args__ = (
        Index("ix_incidents_location_geog", "location_geog", postgresql_using="gist"),
    )


class IncidentEvent(Base):
    __tablename__ = "incident_events"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    incident_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("incidents.id", ondelete="CASCADE"), nullable=False, index=True
    )
    actor_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("users.id"))
    event_type: Mapped[str] = mapped_column(String(64), nullable=False)
    previous_status: Mapped[Optional[str]] = mapped_column(String(40))
    new_status: Mapped[Optional[str]] = mapped_column(String(40))
    details: Mapped[Optional[dict]] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)

    incident: Mapped["Incident"] = relationship(back_populates="events")


class Dispatch(Base):
    __tablename__ = "dispatches"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    incident_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("incidents.id", ondelete="CASCADE"), nullable=False, index=True
    )
    responder_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("responders.id", ondelete="CASCADE"), nullable=False, index=True
    )
    status: Mapped[DispatchStatus] = mapped_column(
        SAEnum(DispatchStatus, name="dispatch_status", native_enum=False),
        nullable=False,
        default=DispatchStatus.OFFERED,
        index=True,
    )
    distance_meters: Mapped[float] = mapped_column(Float, nullable=False)
    eta_seconds: Mapped[int] = mapped_column(Integer, nullable=False)
    attempt_number: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    rejection_reason: Mapped[Optional[str]] = mapped_column(String(255))
    offered_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)
    responded_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    arrived_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    completed_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))

    incident: Mapped["Incident"] = relationship(back_populates="dispatches")
    responder: Mapped["Responder"] = relationship(back_populates="dispatches")


class ResponderLocation(Base):
    __tablename__ = "responder_locations"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    responder_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("responders.id", ondelete="CASCADE"), nullable=False, index=True
    )
    incident_id: Mapped[Optional[str]] = mapped_column(
        String(36), ForeignKey("incidents.id", ondelete="SET NULL"), index=True
    )
    latitude: Mapped[float] = mapped_column(Float, nullable=False)
    longitude: Mapped[float] = mapped_column(Float, nullable=False)
    location_geog: Mapped[str] = mapped_column(GeographyPoint, nullable=False)
    accuracy_meters: Mapped[Optional[float]] = mapped_column(Float)
    speed_mps: Mapped[Optional[float]] = mapped_column(Float)
    heading_deg: Mapped[Optional[float]] = mapped_column(Float)
    recorded_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, index=True
    )
    expires_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), index=True)

    responder: Mapped["Responder"] = relationship(back_populates="location_history")

    __table_args__ = (
        Index("ix_responder_locations_geog", "location_geog", postgresql_using="gist"),
    )


class MLPrediction(Base):
    __tablename__ = "ml_predictions"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    incident_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("incidents.id", ondelete="CASCADE"), nullable=False, index=True
    )
    predicted_category: Mapped[str] = mapped_column(String(40), nullable=False)
    category_confidence: Mapped[float] = mapped_column(Float, nullable=False)
    predicted_severity: Mapped[str] = mapped_column(String(20), nullable=False)
    severity_confidence: Mapped[float] = mapped_column(Float, nullable=False)
    predicted_eta_seconds: Mapped[Optional[int]] = mapped_column(Integer)
    model_version: Mapped[str] = mapped_column(String(64), nullable=False)
    is_advisory_only: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    explanation: Mapped[Optional[dict]] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)

    incident: Mapped["Incident"] = relationship(back_populates="ml_predictions")


class Notification(Base):
    __tablename__ = "notifications"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    incident_id: Mapped[Optional[str]] = mapped_column(
        String(36), ForeignKey("incidents.id", ondelete="SET NULL"), index=True
    )
    channel: Mapped[NotificationChannel] = mapped_column(
        SAEnum(NotificationChannel, name="notification_channel", native_enum=False),
        nullable=False,
        default=NotificationChannel.IN_APP,
    )
    status: Mapped[NotificationStatus] = mapped_column(
        SAEnum(NotificationStatus, name="notification_status", native_enum=False),
        nullable=False,
        default=NotificationStatus.PENDING,
    )
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    payload: Mapped[Optional[dict]] = mapped_column(JSON)
    error_message: Mapped[Optional[str]] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)
    sent_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))
    read_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True))

    user: Mapped["User"] = relationship(back_populates="notifications")


class DeviceToken(Base):
    __tablename__ = "device_tokens"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    token: Mapped[str] = mapped_column(String(512), unique=True, nullable=False)
    platform: Mapped[str] = mapped_column(String(20), nullable=False, default="android")
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    last_seen_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False, default=utcnow)

    user: Mapped["User"] = relationship(back_populates="device_tokens")


class AuditLog(Base):
    __tablename__ = "audit_logs"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_uuid)
    actor_id: Mapped[Optional[str]] = mapped_column(String(36), index=True)
    actor_role: Mapped[Optional[str]] = mapped_column(String(32))
    action: Mapped[str] = mapped_column(String(100), nullable=False, index=True)
    resource_type: Mapped[str] = mapped_column(String(64), nullable=False)
    resource_id: Mapped[Optional[str]] = mapped_column(String(64))
    ip_address: Mapped[Optional[str]] = mapped_column(String(64))
    metadata_json: Mapped[Optional[dict]] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, index=True
    )
    expires_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), index=True)
