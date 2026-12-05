from typing import Any, Optional
from pydantic import BaseModel, Field


class MLClassifyRequest(BaseModel):
    description: str = Field(min_length=2, max_length=2000)
    latitude: Optional[float] = Field(default=28.6139, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(default=77.2090, ge=-180.0, le=180.0)
    hour_of_day: Optional[int] = Field(default=12, ge=0, le=23)
    people_affected: int = Field(default=1, ge=1, le=500)
    has_injury: bool = False
    is_night: bool = False


class MLClassifyResponse(BaseModel):
    predicted_category: str
    category_confidence: float
    category_probabilities: dict[str, float]
    predicted_severity: str
    severity_confidence: float
    severity_probabilities: dict[str, float]
    predicted_eta_seconds: int
    model_version: str
    is_advisory_only: bool = True
    advisory_disclaimer: str = (
        "ML predictions are strictly advisory and never delay or deny emergency SOS dispatch."
    )


class HotspotPoint(BaseModel):
    cluster_id: int
    algorithm: str
    center_latitude: float
    center_longitude: float
    incident_count: int
    dominant_category: str
    avg_severity_score: float


class HotspotResponse(BaseModel):
    algorithm: str
    total_incidents_analyzed: int
    noise_points: int
    hotspots: list[HotspotPoint]
    data_source_label: str


class MLReportResponse(BaseModel):
    generated_at: str
    dataset_notice: str
    dataset_size: int
    train_size: int
    test_size: int
    category_model: dict[str, Any]
    severity_model: dict[str, Any]
    response_time_model: dict[str, Any]
    hotspot_summary: dict[str, Any]
