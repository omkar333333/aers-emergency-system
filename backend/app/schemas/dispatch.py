from datetime import datetime
from typing import Optional
from pydantic import BaseModel, ConfigDict, Field

from app.models.enums import DispatchStatus


class DispatchOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    incident_id: str
    responder_id: str
    status: DispatchStatus
    distance_meters: float
    eta_seconds: int
    attempt_number: int
    rejection_reason: Optional[str]
    offered_at: datetime
    responded_at: Optional[datetime]
    arrived_at: Optional[datetime]
    completed_at: Optional[datetime]
    incident_title: Optional[str] = None
    incident_category: Optional[str] = None
    incident_status: Optional[str] = None
    incident_severity: Optional[str] = None
    incident_latitude: Optional[float] = None
    incident_longitude: Optional[float] = None


class DispatchRejectRequest(BaseModel):
    reason: str = Field(min_length=2, max_length=255)


class ManualDispatchRequest(BaseModel):
    incident_id: str
    responder_id: Optional[str] = None
