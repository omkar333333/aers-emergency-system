from datetime import datetime
from typing import Optional
from pydantic import BaseModel, ConfigDict, Field

from app.models.enums import UserRole
from app.schemas.types import AppEmailStr


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    email: AppEmailStr
    phone: str
    full_name: str
    role: UserRole
    is_active: bool
    location_consent_granted: bool
    location_consent_updated_at: Optional[datetime] = None
    blood_group: Optional[str] = None
    medical_notes: Optional[str] = None
    profile_image_url: Optional[str] = None
    created_at: datetime


class UserUpdateRequest(BaseModel):
    full_name: Optional[str] = Field(default=None, min_length=2, max_length=120)
    phone: Optional[str] = Field(default=None, min_length=7, max_length=20)
    location_consent_granted: Optional[bool] = None
    blood_group: Optional[str] = Field(default=None, max_length=10)
    medical_notes: Optional[str] = Field(default=None, max_length=500)


class EmergencyContactCreate(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    phone: str = Field(min_length=7, max_length=20, pattern=r"^\+?[0-9\-\s]{7,20}$")
    relationship_label: str = Field(min_length=2, max_length=60)
    priority: int = Field(default=1, ge=1, le=10)
    notify_on_sos: bool = True


class EmergencyContactOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    user_id: str
    name: str
    phone: str
    relationship_label: str
    priority: int
    notify_on_sos: bool
    created_at: datetime


class DeviceTokenRegisterRequest(BaseModel):
    token: str = Field(min_length=10, max_length=512)
    platform: str = Field(default="android", pattern=r"^(android|ios|web)$")
