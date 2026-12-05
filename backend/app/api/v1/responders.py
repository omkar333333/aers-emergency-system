from datetime import datetime, timedelta, timezone
from typing import List, Optional

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.deps import get_current_user, require_roles
from app.db.session import get_db
from app.models.enums import ResponderStatus, UserRole, VerificationStatus
from app.models.models import Dispatch, Incident, Responder, ResponderLocation, User, make_wkt_point
from app.schemas.responder import (
    NearbyResponderOut,
    ResponderAvailabilityUpdate,
    ResponderLocationUpdate,
    ResponderOut,
)
from app.services.geo import find_nearby_verified_responders
from app.services.websocket_manager import ws_manager

router = APIRouter(prefix="/responders", tags=["Responders & Live Tracking"])


@router.get("/nearby", response_model=List[NearbyResponderOut])
def get_nearby_responders(
    latitude: float = Query(ge=-90.0, le=90.0),
    longitude: float = Query(ge=-180.0, le=180.0),
    radius_meters: float = Query(default=15000.0, ge=500.0, le=100000.0),
    preferred_type: Optional[str] = None,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    matches = find_nearby_verified_responders(
        db,
        latitude=latitude,
        longitude=longitude,
        radius_meters=radius_meters,
        preferred_type=preferred_type,
        limit=10,
    )
    return [
        NearbyResponderOut(
            responder=ResponderOut.model_validate(r),
            distance_meters=round(dist, 2),
            eta_seconds=eta,
        )
        for r, dist, eta in matches
    ]


@router.get("/me", response_model=ResponderOut)
def get_my_responder_profile(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.RESPONDER, UserRole.ADMIN)),
):
    responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
    if responder is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Responder profile not found")
    return responder


@router.patch("/me/availability", response_model=ResponderOut)
def update_availability(
    payload: ResponderAvailabilityUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.RESPONDER)),
):
    responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
    if responder is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Responder profile not found")
    if responder.verification_status != VerificationStatus.VERIFIED:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Responder must be verified before going online (current status: {responder.verification_status.value}).",
        )
    responder.availability_status = payload.availability_status
    db.commit()
    db.refresh(responder)
    return responder


@router.post("/me/location", response_model=ResponderOut)
def update_responder_location(
    payload: ResponderLocationUpdate,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.RESPONDER)),
):
    settings = get_settings()
    if not current_user.location_consent_granted:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Location sharing consent must be granted before streaming responder coordinates.",
        )
    responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
    if responder is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Responder profile not found")

    effective_incident_id = payload.incident_id
    if not effective_incident_id:
        from app.models.enums import DispatchStatus

        active_disp = (
            db.query(Dispatch)
            .filter(
                Dispatch.responder_id == responder.id,
                Dispatch.status == DispatchStatus.ACCEPTED,
            )
            .order_by(Dispatch.responded_at.desc(), Dispatch.offered_at.desc())
            .first()
        )
        if active_disp is not None:
            effective_incident_id = active_disp.incident_id

    now = datetime.now(timezone.utc)
    geog = make_wkt_point(payload.latitude, payload.longitude)
    responder.current_latitude = payload.latitude
    responder.current_longitude = payload.longitude
    responder.current_location_geog = geog
    responder.last_location_at = now

    loc_row = ResponderLocation(
        responder_id=responder.id,
        incident_id=effective_incident_id,
        latitude=payload.latitude,
        longitude=payload.longitude,
        location_geog=geog,
        accuracy_meters=payload.accuracy_meters,
        speed_mps=payload.speed_mps,
        heading_deg=payload.heading_deg,
        recorded_at=now,
        expires_at=now + timedelta(days=settings.LOCATION_RETENTION_DAYS),
    )
    db.add(loc_row)
    db.commit()
    db.refresh(responder)

    if effective_incident_id:
        background_tasks.add_task(
            ws_manager.broadcast_incident_update,
            effective_incident_id,
            "responder_location",
            {
                "responder_id": responder.id,
                "incident_id": effective_incident_id,
                "latitude": payload.latitude,
                "longitude": payload.longitude,
                "speed_mps": payload.speed_mps,
                "heading_deg": payload.heading_deg,
                "recorded_at": now.isoformat(),
            },
        )
    return responder


@router.get("/incident/{incident_id}/track")
def get_responder_tracking_for_incident(
    incident_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    incident = db.get(Incident, incident_id)
    if incident is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Incident not found")

    if current_user.role == UserRole.USER and incident.reporter_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to view tracking for this incident")

    if current_user.role == UserRole.RESPONDER and incident.reporter_id != current_user.id:
        responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
        assigned = (
            responder is not None
            and db.query(Dispatch)
            .filter(Dispatch.incident_id == incident.id, Dispatch.responder_id == responder.id)
            .first()
            is not None
        )
        if not assigned:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not assigned to this incident")

    settings = get_settings()
    now = datetime.now(timezone.utc)
    points = (
        db.query(ResponderLocation)
        .filter(ResponderLocation.incident_id == incident_id)
        .order_by(ResponderLocation.recorded_at.desc())
        .limit(50)
        .all()
    )
    out = []
    resp_cache: dict[str, Responder | None] = {}
    for p in points:
        rec_at = p.recorded_at if p.recorded_at.tzinfo else p.recorded_at.replace(tzinfo=timezone.utc)
        if p.responder_id not in resp_cache:
            resp_cache[p.responder_id] = db.get(Responder, p.responder_id)
        resp_obj = resp_cache[p.responder_id]
        out.append(
            {
                "id": p.id,
                "responder_id": p.responder_id,
                "organization": resp_obj.organization if resp_obj else None,
                "responder_type": resp_obj.responder_type if resp_obj else None,
                "latitude": p.latitude,
                "longitude": p.longitude,
                "accuracy_meters": p.accuracy_meters,
                "speed_mps": p.speed_mps,
                "heading_deg": p.heading_deg,
                "recorded_at": rec_at.isoformat(),
                "is_stale": (now - rec_at).total_seconds() > settings.STALE_LOCATION_THRESHOLD_SECONDS,
            }
        )

    if not out:
        from app.models.enums import DispatchStatus

        active_disp = (
            db.query(Dispatch)
            .filter(
                Dispatch.incident_id == incident_id,
                Dispatch.status.in_([DispatchStatus.ACCEPTED, DispatchStatus.OFFERED]),
            )
            .order_by(Dispatch.offered_at.desc())
            .first()
        )
        if active_disp:
            resp = db.get(Responder, active_disp.responder_id)
            if resp and resp.current_latitude is not None and resp.current_longitude is not None:
                rec_at = resp.last_location_at or active_disp.offered_at
                if rec_at.tzinfo is None:
                    rec_at = rec_at.replace(tzinfo=timezone.utc)
                out.append(
                    {
                        "id": f"initial-{resp.id}",
                        "responder_id": resp.id,
                        "organization": resp.organization,
                        "responder_type": resp.responder_type,
                        "latitude": resp.current_latitude,
                        "longitude": resp.current_longitude,
                        "accuracy_meters": None,
                        "speed_mps": 0.0,
                        "heading_deg": 0.0,
                        "recorded_at": rec_at.isoformat(),
                        "is_stale": (now - rec_at).total_seconds() > settings.STALE_LOCATION_THRESHOLD_SECONDS,
                    }
                )
    return out
