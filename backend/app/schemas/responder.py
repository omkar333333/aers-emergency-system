from datetime import datetime
from typing import Optional
from pydantic import BaseModel, ConfigDict, Field

from app.models.enums import ResponderStatus, VerificationStatus


class ResponderOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    user_id: str
    responder_type: str
    badge_or_license_no: str
    organization: str
    verification_status: VerificationStatus
    verified_by: Optional[str]
    verified_at: Optional[datetime]
    availability_status: ResponderStatus
    current_latitude: Optional[float]
    current_longitude: Optional[float]
    last_location_at: Optional[datetime]
    is_simulated: bool
    created_at: datetime


class ResponderAvailabilityUpdate(BaseModel):
    availability_status: ResponderStatus


class ResponderLocationUpdate(BaseModel):
    latitude: float = Field(ge=-90.0, le=90.0)
    longitude: float = Field(ge=-180.0, le=180.0)
    accuracy_meters: Optional[float] = Field(default=10.0, ge=0.0, le=10000.0)
    speed_mps: Optional[float] = Field(default=0.0, ge=0.0, le=100.0)
    heading_deg: Optional[float] = Field(default=0.0, ge=0.0, le=360.0)
    incident_id: Optional[str] = None


class ResponderVerifyRequest(BaseModel):
    verification_status: VerificationStatus


class NearbyResponderOut(BaseModel):
    responder: ResponderOut
    distance_meters: float
    eta_seconds: int
