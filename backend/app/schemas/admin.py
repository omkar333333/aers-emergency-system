from datetime import datetime
from typing import Any, Optional
from pydantic import BaseModel, ConfigDict

from app.models.enums import NotificationChannel, NotificationStatus, UserRole


class AdminUserStatusUpdate(BaseModel):
    is_active: bool
    role: Optional[UserRole] = None


class NotificationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    user_id: str
    incident_id: Optional[str]
    channel: NotificationChannel
    status: NotificationStatus
    title: str
    body: str
    payload: Optional[dict[str, Any]]
    error_message: Optional[str]
    created_at: datetime
    sent_at: Optional[datetime]
    read_at: Optional[datetime]


class AuditLogOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    actor_id: Optional[str]
    actor_role: Optional[str]
    action: str
    resource_type: str
    resource_id: Optional[str]
    ip_address: Optional[str]
    metadata_json: Optional[dict[str, Any]]
    created_at: datetime
