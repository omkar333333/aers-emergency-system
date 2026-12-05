from datetime import datetime
from typing import Any, Optional
from pydantic import BaseModel, ConfigDict, Field

from app.models.enums import EmergencyCategory, IncidentStatus, SeverityLevel


class SOSCreateRequest(BaseModel):
    idempotency_key: str = Field(min_length=8, max_length=128)
    category: EmergencyCategory = EmergencyCategory.OTHER
    title: Optional[str] = Field(default=None, max_length=200)
    description: Optional[str] = Field(default=None, max_length=2000)
    latitude: float = Field(ge=-90.0, le=90.0)
    longitude: float = Field(ge=-180.0, le=180.0)
    accuracy_meters: Optional[float] = Field(default=None, ge=0.0, le=50000.0)
    location_captured_at: Optional[datetime] = None
    address_hint: Optional[str] = Field(default=None, max_length=255)
    is_demo: Optional[bool] = None
    auto_dispatch: bool = True


class IncidentStatusUpdateRequest(BaseModel):
    status: IncidentStatus
    notes: Optional[str] = Field(default=None, max_length=500)


class IncidentEventOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    incident_id: str
    actor_id: Optional[str]
    event_type: str
    previous_status: Optional[str]
    new_status: Optional[str]
    details: Optional[dict[str, Any]]
    created_at: datetime


class MLPredictionOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    incident_id: str
    predicted_category: str
    category_confidence: float
    predicted_severity: str
    severity_confidence: float
    predicted_eta_seconds: Optional[int]
    model_version: str
    is_advisory_only: bool
    explanation: Optional[dict[str, Any]]
    created_at: datetime


class IncidentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reporter_id: str
    idempotency_key: str
    category: EmergencyCategory
    user_selected_category: Optional[EmergencyCategory]
    status: IncidentStatus
    severity: SeverityLevel
    title: str
    description: Optional[str]
    latitude: float
    longitude: float
    accuracy_meters: Optional[float]
    location_captured_at: Optional[datetime]
    is_location_stale: bool
    is_low_accuracy: bool
    address_hint: Optional[str]
    is_demo: bool
    sos_triggered_at: datetime
    acknowledged_at: Optional[datetime]
    resolved_at: Optional[datetime]
    created_at: datetime
    updated_at: datetime


class SOSDeliveryResponse(BaseModel):
    incident: IncidentOut
    deduplicated: bool = False
    delivery_state: str = "delivered"
    warnings: list[str] = Field(default_factory=list)
    advisory_ml: Optional[MLPredictionOut] = None
    dispatch_status: str
    assigned_dispatch_id: Optional[str] = None
    assigned_responder_id: Optional[str] = None
    manual_fallback_notice: str = (
        "Academic Prototype Notice: Not an official emergency dispatch network. "
        "In a real emergency in India, dial 112 immediately."
    )
