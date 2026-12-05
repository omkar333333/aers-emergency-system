from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.core.deps import get_current_user, require_roles
from app.db.session import get_db
from app.ml.hotspots import detect_hotspots
from app.ml.inference import advisory_ml_service
from app.ml.train import train_and_evaluate
from app.models.enums import UserRole
from app.models.models import User
from app.schemas.ml import HotspotResponse, MLClassifyRequest, MLClassifyResponse, MLReportResponse

router = APIRouter(prefix="/ml", tags=["Machine Learning & Hotspots"])


@router.post("/classify", response_model=MLClassifyResponse)
def classify_emergency_advisory(
    payload: MLClassifyRequest,
    current_user: User = Depends(get_current_user),
):
    result = advisory_ml_service.predict_advisory(
        description=payload.description,
        hour_of_day=payload.hour_of_day,
        people_affected=payload.people_affected,
        has_injury=payload.has_injury,
        is_night=payload.is_night,
    )
    return MLClassifyResponse(**result)


@router.post("/predict-severity", response_model=MLClassifyResponse)
def predict_severity_alias(
    payload: MLClassifyRequest,
    current_user: User = Depends(get_current_user),
):
    return classify_emergency_advisory(payload=payload, current_user=current_user)


@router.get("/model-info", response_model=MLReportResponse)
def get_model_info_alias(
    current_user: User = Depends(get_current_user),
):
    rep = advisory_ml_service.get_evaluation_report()
    return MLReportResponse(
        generated_at=rep["generated_at"],
        dataset_notice=rep["dataset_notice"],
        dataset_size=rep["dataset_size"],
        train_size=rep["train_size"],
        test_size=rep["test_size"],
        category_model=rep["category_model"],
        severity_model=rep["severity_model"],
        response_time_model=rep["response_time_model"],
        hotspot_summary=rep["hotspot_summary"],
    )


@router.get("/hotspots", response_model=HotspotResponse)
def get_geographic_hotspots(
    algorithm: str = Query(default="dbscan", pattern="^(dbscan|kmeans)$"),
    eps_km: float = Query(default=2.5, ge=0.2, le=50.0),
    min_samples: int = Query(default=3, ge=2, le=100),
    n_clusters: int = Query(default=5, ge=1, le=20),
    include_synthetic_baseline: bool = Query(default=True),
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN, UserRole.RESPONDER)),
):
    return detect_hotspots(
        db=db,
        algorithm=algorithm,
        eps_km=eps_km,
        min_samples=min_samples,
        n_clusters=n_clusters,
        include_synthetic_baseline=include_synthetic_baseline,
    )


@router.get("/report", response_model=MLReportResponse)
def get_ml_evaluation_report(
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    rep = advisory_ml_service.get_evaluation_report()
    return MLReportResponse(
        generated_at=rep["generated_at"],
        dataset_notice=rep["dataset_notice"],
        dataset_size=rep["dataset_size"],
        train_size=rep["train_size"],
        test_size=rep["test_size"],
        category_model=rep["category_model"],
        severity_model=rep["severity_model"],
        response_time_model=rep["response_time_model"],
        hotspot_summary=rep["hotspot_summary"],
    )


@router.post("/retrain", response_model=MLReportResponse)
def retrain_ml_models(
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    rep = train_and_evaluate()
    advisory_ml_service._loaded = False
    advisory_ml_service.ensure_loaded()
    return MLReportResponse(
        generated_at=rep["generated_at"],
        dataset_notice=rep["dataset_notice"],
        dataset_size=rep["dataset_size"],
        train_size=rep["train_size"],
        test_size=rep["test_size"],
        category_model=rep["category_model"],
        severity_model=rep["severity_model"],
        response_time_model=rep["response_time_model"],
        hotspot_summary=rep["hotspot_summary"],
    )
