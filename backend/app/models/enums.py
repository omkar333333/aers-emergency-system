from enum import Enum


class UserRole(str, Enum):
    USER = "USER"
    RESPONDER = "RESPONDER"
    ADMIN = "ADMIN"


class EmergencyCategory(str, Enum):
    MEDICAL = "medical"
    ACCIDENT = "accident"
    FIRE = "fire"
    PERSONAL_SAFETY = "personal_safety"
    NATURAL_DISASTER = "natural_disaster"
    OTHER = "other"


class IncidentStatus(str, Enum):
    REPORTED = "reported"
    DISPATCHING = "dispatching"
    ASSIGNED = "assigned"
    EN_ROUTE = "en_route"
    ARRIVED = "arrived"
    IN_PROGRESS = "in_progress"
    RESOLVED = "resolved"
    CANCELLED = "cancelled"
    NO_RESPONDER = "no_responder"


class SeverityLevel(str, Enum):
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    CRITICAL = "critical"


class ResponderStatus(str, Enum):
    OFFLINE = "offline"
    AVAILABLE = "available"
    BUSY = "busy"
    ON_SCENE = "on_scene"


class VerificationStatus(str, Enum):
    PENDING = "pending"
    VERIFIED = "verified"
    REJECTED = "rejected"
    SUSPENDED = "suspended"


class DispatchStatus(str, Enum):
    OFFERED = "offered"
    ACCEPTED = "accepted"
    REJECTED = "rejected"
    CANCELLED = "cancelled"
    EXPIRED = "expired"
    COMPLETED = "completed"


class NotificationChannel(str, Enum):
    FCM = "fcm"
    WEBSOCKET = "websocket"
    IN_APP = "in_app"
    DEMO_SIMULATED = "demo_simulated"


class NotificationStatus(str, Enum):
    PENDING = "pending"
    SENT = "sent"
    FAILED = "failed"
    READ = "read"
