from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.core.deps import require_roles
from app.db.session import get_db
from app.ml.hotspots import detect_hotspots
from app.models.enums import UserRole
from app.models.models import User
from app.services.analytics import compute_system_analytics

router = APIRouter(prefix="/analytics", tags=["Analytics & Heatmaps"])


@router.get("/overview")
def get_analytics_overview(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return compute_system_analytics(db)


@router.get("/summary")
def get_analytics_summary(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return compute_system_analytics(db)["summary"]


@router.get("/incidents")
def get_analytics_incidents(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    data = compute_system_analytics(db)
    return {"breakdowns": data["breakdowns"], "heatmap_points": data["heatmap_points"]}


@router.get("/hotspots")
def get_analytics_hotspots(
    algorithm: str = Query(default="dbscan", pattern="^(dbscan|kmeans)$"),
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return detect_hotspots(db=db, algorithm=algorithm)


@router.get("/response-times")
def get_analytics_response_times(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return compute_system_analytics(db)["response_time_metrics"]
