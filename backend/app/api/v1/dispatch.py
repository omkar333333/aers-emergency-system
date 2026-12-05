from datetime import datetime, timezone
from typing import List

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.core.deps import require_roles
from app.db.session import get_db
from app.models.enums import (
    DispatchStatus,
    IncidentStatus,
    ResponderStatus,
    UserRole,
)
from app.models.models import Dispatch, Incident, IncidentEvent, Responder, User
from app.schemas.dispatch import DispatchOut, DispatchRejectRequest, ManualDispatchRequest
from app.services.audit import record_audit_log
from app.services.dispatch import offer_nearest_responder
from app.services.notifications import create_and_send_notification
from app.services.websocket_manager import ws_manager

router = APIRouter(prefix="/dispatch", tags=["Dispatch Management"])


def _serialize_dispatch(db: Session, d: Dispatch) -> DispatchOut:
    """Serialize a dispatch offer enriched with target incident metadata for responder UIs."""
    out = DispatchOut.model_validate(d)
    inc = db.get(Incident, d.incident_id)
    if inc is not None:
        out.incident_title = inc.title
        out.incident_category = inc.category.value
        out.incident_status = inc.status.value
        out.incident_severity = inc.severity.value
        out.incident_latitude = inc.latitude
        out.incident_longitude = inc.longitude
    return out


@router.get("/me", response_model=List[DispatchOut])
def list_my_dispatches(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.RESPONDER)),
):
    responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
    if responder is None:
        return []
    rows = (
        db.query(Dispatch)
        .filter(Dispatch.responder_id == responder.id)
        .order_by(Dispatch.offered_at.desc())
        .limit(50)
        .all()
    )
    return [_serialize_dispatch(db, d) for d in rows]


@router.post("/{dispatch_id}/accept", response_model=DispatchOut)
def accept_dispatch(
    dispatch_id: str,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.RESPONDER)),
):
    responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
    dispatch = db.get(Dispatch, dispatch_id)
    if dispatch is None or responder is None or dispatch.responder_id != responder.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Dispatch offer not found")
    if dispatch.status != DispatchStatus.OFFERED:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Dispatch is no longer open (status={dispatch.status.value})",
        )

    now = datetime.now(timezone.utc)
    # Atomic conditional update prevents concurrent double-acceptance of the same dispatch
    updated_rows = (
        db.query(Dispatch)
        .filter(Dispatch.id == dispatch_id, Dispatch.status == DispatchStatus.OFFERED)
        .update(
            {
                Dispatch.status: DispatchStatus.ACCEPTED,
                Dispatch.responded_at: now,
            },
            synchronize_session=False,
        )
    )
    if updated_rows != 1:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Dispatch offer was already accepted or closed.",
        )
    db.refresh(dispatch)
    # Cancel any other open offers on the same incident
    db.query(Dispatch).filter(
        Dispatch.incident_id == dispatch.incident_id,
        Dispatch.id != dispatch.id,
        Dispatch.status == DispatchStatus.OFFERED,
    ).update({Dispatch.status: DispatchStatus.CANCELLED}, synchronize_session=False)
    responder.availability_status = ResponderStatus.BUSY

    incident = db.get(Incident, dispatch.incident_id)
    if incident:
        prev = incident.status.value
        incident.status = IncidentStatus.ASSIGNED
        if incident.acknowledged_at is None:
            incident.acknowledged_at = now
        db.add(
            IncidentEvent(
                incident_id=incident.id,
                actor_id=current_user.id,
                event_type="dispatch_accepted",
                previous_status=prev,
                new_status=IncidentStatus.ASSIGNED.value,
                details={"dispatch_id": dispatch.id, "responder_id": responder.id},
            )
        )
        create_and_send_notification(
            db=db,
            user_id=incident.reporter_id,
            incident_id=incident.id,
            title="Responder Assigned",
            body=f"{responder.organization} accepted your SOS and is preparing to depart (ETA ~{max(1, dispatch.eta_seconds // 60)} min).",
            payload={"incident_id": incident.id, "responder_id": responder.id},
            is_demo=incident.is_demo,
        )

    db.commit()
    db.refresh(dispatch)
    if incident:
        background_tasks.add_task(
            ws_manager.broadcast_incident_update,
            incident.id,
            "dispatch_accepted",
            {
                "incident_id": incident.id,
                "dispatch_id": dispatch.id,
                "responder_id": responder.id,
                "eta_seconds": dispatch.eta_seconds,
            },
        )
    return _serialize_dispatch(db, dispatch)


@router.post("/{dispatch_id}/reject", response_model=DispatchOut)
def reject_dispatch(
    dispatch_id: str,
    payload: DispatchRejectRequest,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.RESPONDER)),
):
    responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
    dispatch = db.get(Dispatch, dispatch_id)
    if dispatch is None or responder is None or dispatch.responder_id != responder.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Dispatch offer not found")
    if dispatch.status != DispatchStatus.OFFERED:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Cannot reject dispatch in status {dispatch.status.value}",
        )

    now = datetime.now(timezone.utc)
    dispatch.status = DispatchStatus.REJECTED
    dispatch.rejection_reason = payload.reason.strip()
    dispatch.responded_at = now

    incident = db.get(Incident, dispatch.incident_id)
    next_dispatch = None
    if incident:
        db.add(
            IncidentEvent(
                incident_id=incident.id,
                actor_id=current_user.id,
                event_type="dispatch_rejected",
                previous_status=incident.status.value,
                new_status=IncidentStatus.DISPATCHING.value,
                details={"responder_id": responder.id, "reason": payload.reason},
            )
        )
        # Automatically attempt fallback re-dispatch to next nearest responder
        next_dispatch = offer_nearest_responder(db, incident, actor_id=current_user.id)

    db.commit()
    db.refresh(dispatch)
    if incident:
        background_tasks.add_task(
            ws_manager.broadcast_incident_update,
            incident.id,
            "dispatch_reassigned" if next_dispatch else "no_responder",
            {
                "incident_id": incident.id,
                "rejected_dispatch_id": dispatch.id,
                "next_dispatch_id": next_dispatch.id if next_dispatch else None,
                "status": incident.status.value,
            },
        )
    return _serialize_dispatch(db, dispatch)


@router.post("/manual", response_model=DispatchOut, status_code=status.HTTP_201_CREATED)
def admin_manual_dispatch(
    payload: ManualDispatchRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    incident = db.get(Incident, payload.incident_id)
    if incident is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Incident not found")
    dispatch = offer_nearest_responder(
        db,
        incident,
        actor_id=current_user.id,
        preferred_responder_id=payload.responder_id,
    )
    if dispatch is None:
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="No eligible verified available responder found for dispatch.",
        )
    record_audit_log(
        db,
        action="manual_dispatch",
        resource_type="dispatch",
        resource_id=dispatch.id,
        actor_id=current_user.id,
        actor_role=current_user.role.value,
        metadata={"incident_id": incident.id, "responder_id": dispatch.responder_id},
    )
    db.commit()
    db.refresh(dispatch)
    return _serialize_dispatch(db, dispatch)
