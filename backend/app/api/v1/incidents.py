from datetime import datetime, timezone
from typing import List, Optional

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request, status
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.deps import get_current_user
from app.core.rate_limit import client_identifier, rate_limiter
from app.db.session import get_db
from app.ml.inference import advisory_ml_service
from app.models.enums import (
    DispatchStatus,
    EmergencyCategory,
    IncidentStatus,
    SeverityLevel,
    UserRole,
)
from app.models.models import (
    Dispatch,
    EmergencyContact,
    Incident,
    IncidentEvent,
    MLPrediction,
    Responder,
    User,
    make_wkt_point,
)
from app.schemas.incident import (
    IncidentEventOut,
    IncidentOut,
    IncidentStatusUpdateRequest,
    MLPredictionOut,
    SOSCreateRequest,
    SOSDeliveryResponse,
)
from app.services.audit import record_audit_log
from app.services.dispatch import offer_nearest_responder
from app.services.notifications import create_and_send_notification
from app.services.websocket_manager import ws_manager

router = APIRouter(prefix="/incidents", tags=["Incidents & SOS"])


async def _broadcast_sos_events(incident_data: dict, responder_user_id: Optional[str], responder_id: Optional[str]):
    await ws_manager.broadcast_incident_update(
        incident_data["id"], "sos_created", incident_data
    )
    if responder_id:
        await ws_manager.broadcast_to_responder(
            responder_id, "dispatch_offered", incident_data
        )
    if responder_user_id:
        await ws_manager.broadcast_to_user(
            responder_user_id, "notification", {"title": "New SOS Dispatch", "incident_id": incident_data["id"]}
        )


@router.post("/sos", response_model=SOSDeliveryResponse, status_code=status.HTTP_201_CREATED)
def trigger_sos(
    payload: SOSCreateRequest,
    request: Request,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Create an emergency SOS incident with idempotency protection, GPS quality checks,
    non-blocking advisory ML classification, and automatic nearest-responder dispatch.
    """
    settings = get_settings()
    rate_limiter.check(
        f"sos:{current_user.id}",
        settings.SOS_RATE_LIMIT_PER_MINUTE,
        window_seconds=60,
    )

    # 1. Idempotency check (safe offline queue retries never create duplicate SOS records)
    existing_idem = (
        db.query(Incident)
        .filter(Incident.idempotency_key == payload.idempotency_key)
        .first()
    )
    if existing_idem:
        if existing_idem.reporter_id != current_user.id and current_user.role != UserRole.ADMIN:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Idempotency key belongs to another user")
        latest_ml = (
            db.query(MLPrediction)
            .filter(MLPrediction.incident_id == existing_idem.id)
            .order_by(MLPrediction.created_at.desc())
            .first()
        )
        latest_dispatch = (
            db.query(Dispatch)
            .filter(Dispatch.incident_id == existing_idem.id)
            .order_by(Dispatch.offered_at.desc())
            .first()
        )
        return SOSDeliveryResponse(
            incident=IncidentOut.model_validate(existing_idem),
            deduplicated=True,
            delivery_state="delivered",
            warnings=["Duplicate retry detected via idempotency_key; returned existing SOS incident."],
            advisory_ml=MLPredictionOut.model_validate(latest_ml) if latest_ml else None,
            dispatch_status=existing_idem.status.value,
            assigned_dispatch_id=latest_dispatch.id if latest_dispatch else None,
            assigned_responder_id=latest_dispatch.responder_id if latest_dispatch else None,
        )

    # 2. Duplicate active SOS prevention window (same user, active SOS within 30s unless different category)
    now = datetime.now(timezone.utc)
    recent_active = (
        db.query(Incident)
        .filter(
            Incident.reporter_id == current_user.id,
            Incident.status.not_in(
                [
                    IncidentStatus.RESOLVED,
                    IncidentStatus.CANCELLED,
                ]
            ),
        )
        .order_by(Incident.created_at.desc())
        .first()
    )
    if recent_active:
        created_at = recent_active.created_at
        if created_at.tzinfo is None:
            created_at = created_at.replace(tzinfo=timezone.utc)
        if (now - created_at).total_seconds() < 30 and recent_active.category == payload.category:
            latest_dispatch = (
                db.query(Dispatch)
                .filter(Dispatch.incident_id == recent_active.id)
                .order_by(Dispatch.offered_at.desc())
                .first()
            )
            return SOSDeliveryResponse(
                incident=IncidentOut.model_validate(recent_active),
                deduplicated=True,
                delivery_state="delivered",
                warnings=["Active SOS already triggered within last 30 seconds; prevented duplicate SOS."],
                dispatch_status=recent_active.status.value,
                assigned_dispatch_id=latest_dispatch.id if latest_dispatch else None,
                assigned_responder_id=latest_dispatch.responder_id if latest_dispatch else None,
            )

    # 3. GPS quality & staleness checks (never block SOS; attach clear warnings!)
    warnings: list[str] = []
    if not current_user.location_consent_granted:
        warnings.append("Location consent not previously toggled; captured single-event SOS coordinates for emergency response.")

    is_low_accuracy = False
    if payload.accuracy_meters is not None and payload.accuracy_meters > settings.MAX_ACCEPTABLE_GPS_ACCURACY_METERS:
        is_low_accuracy = True
        warnings.append(
            f"GPS accuracy is degraded ({round(payload.accuracy_meters, 1)}m > {settings.MAX_ACCEPTABLE_GPS_ACCURACY_METERS}m)."
        )

    is_location_stale = False
    captured_at = payload.location_captured_at or now
    if captured_at.tzinfo is None:
        captured_at = captured_at.replace(tzinfo=timezone.utc)
    if (now - captured_at).total_seconds() > settings.STALE_LOCATION_THRESHOLD_SECONDS:
        is_location_stale = True
        warnings.append("GPS fix is older than threshold; marked as stale location.")

    title = (payload.title or f"SOS {payload.category.value.replace('_', ' ').title()} Alert").strip()
    is_demo = payload.is_demo if payload.is_demo is not None else settings.DEMO_MODE

    incident = Incident(
        reporter_id=current_user.id,
        idempotency_key=payload.idempotency_key,
        category=payload.category,
        user_selected_category=payload.category,
        status=IncidentStatus.REPORTED,
        severity=SeverityLevel.HIGH,
        title=title,
        description=payload.description,
        latitude=payload.latitude,
        longitude=payload.longitude,
        location_geog=make_wkt_point(payload.latitude, payload.longitude),
        accuracy_meters=payload.accuracy_meters,
        location_captured_at=captured_at,
        is_location_stale=is_location_stale,
        is_low_accuracy=is_low_accuracy,
        address_hint=payload.address_hint,
        is_demo=is_demo,
        sos_triggered_at=now,
    )
    db.add(incident)
    db.flush()

    db.add(
        IncidentEvent(
            incident_id=incident.id,
            actor_id=current_user.id,
            event_type="sos_created",
            new_status=IncidentStatus.REPORTED.value,
            details={
                "category": payload.category.value,
                "accuracy_meters": payload.accuracy_meters,
                "is_low_accuracy": is_low_accuracy,
                "is_location_stale": is_location_stale,
                "is_demo": is_demo,
            },
        )
    )

    # 4. Advisory ML prediction (NEVER delays or denies SOS)
    desc_for_ml = payload.description or title
    ml_res = advisory_ml_service.predict_advisory(
        description=desc_for_ml,
        hour_of_day=now.hour,
        is_night=(now.hour >= 22 or now.hour <= 5),
    )
    try:
        advisory_severity = SeverityLevel(ml_res["predicted_severity"])
    except ValueError:
        advisory_severity = SeverityLevel.HIGH
    incident.severity = advisory_severity

    ml_row = MLPrediction(
        incident_id=incident.id,
        predicted_category=ml_res["predicted_category"],
        category_confidence=ml_res["category_confidence"],
        predicted_severity=ml_res["predicted_severity"],
        severity_confidence=ml_res["severity_confidence"],
        predicted_eta_seconds=ml_res["predicted_eta_seconds"],
        model_version=ml_res["model_version"],
        is_advisory_only=True,
        explanation={
            "category_probabilities": ml_res["category_probabilities"],
            "severity_probabilities": ml_res["severity_probabilities"],
            "note": "Advisory only; user SOS category preserved.",
        },
    )
    db.add(ml_row)

    # 5. Notify emergency contacts (persisted in-app / demo log)
    contacts = (
        db.query(EmergencyContact)
        .filter(EmergencyContact.user_id == current_user.id, EmergencyContact.notify_on_sos.is_(True))
        .all()
    )
    if contacts:
        db.add(
            IncidentEvent(
                incident_id=incident.id,
                actor_id=current_user.id,
                event_type="emergency_contacts_notified",
                details={"contact_count": len(contacts), "demo_mode": is_demo},
            )
        )

    # Confirm SOS delivery to reporter
    create_and_send_notification(
        db=db,
        user_id=current_user.id,
        incident_id=incident.id,
        title="SOS Received & Confirmed",
        body=f"Your {incident.category.value} SOS alert has been logged and dispatch is underway.",
        payload={"incident_id": incident.id, "status": incident.status.value},
        is_demo=is_demo,
    )

    # 6. Auto-dispatch nearest verified responder
    dispatch = None
    responder_user_id = None
    if payload.auto_dispatch:
        dispatch = offer_nearest_responder(db, incident, actor_id=current_user.id)
        if dispatch:
            resp = db.get(Responder, dispatch.responder_id)
            responder_user_id = resp.user_id if resp else None

    record_audit_log(
        db,
        action="sos_triggered",
        resource_type="incident",
        resource_id=incident.id,
        actor_id=current_user.id,
        actor_role=current_user.role.value,
        ip_address=request.client.host if request.client else None,
        metadata={"category": incident.category.value, "status": incident.status.value},
    )

    db.commit()
    db.refresh(incident)
    db.refresh(ml_row)

    incident_payload = IncidentOut.model_validate(incident).model_dump(mode="json")
    background_tasks.add_task(
        _broadcast_sos_events,
        incident_payload,
        responder_user_id,
        dispatch.responder_id if dispatch else None,
    )

    return SOSDeliveryResponse(
        incident=IncidentOut.model_validate(incident),
        deduplicated=False,
        delivery_state="delivered",
        warnings=warnings,
        advisory_ml=MLPredictionOut.model_validate(ml_row),
        dispatch_status=incident.status.value,
        assigned_dispatch_id=dispatch.id if dispatch else None,
        assigned_responder_id=dispatch.responder_id if dispatch else None,
    )


@router.get("", response_model=List[IncidentOut])
def list_incidents(
    status_filter: Optional[IncidentStatus] = None,
    category: Optional[EmergencyCategory] = None,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    query = db.query(Incident)
    if current_user.role == UserRole.USER:
        query = query.filter(Incident.reporter_id == current_user.id)
    elif current_user.role == UserRole.RESPONDER:
        responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
        if responder is None:
            return []
        assigned_incident_ids = [
            d.incident_id
            for d in db.query(Dispatch).filter(Dispatch.responder_id == responder.id).all()
        ]
        query = query.filter(
            (Incident.id.in_(assigned_incident_ids)) | (Incident.reporter_id == current_user.id)
        )
    # ADMIN sees all incidents

    if status_filter:
        query = query.filter(Incident.status == status_filter)
    if category:
        query = query.filter(Incident.category == category)

    return query.order_by(Incident.created_at.desc()).limit(200).all()


@router.get("/active", response_model=List[IncidentOut])
def list_active_incidents(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    items = list_incidents(status_filter=None, category=None, db=db, current_user=current_user)
    return [
        i
        for i in items
        if i.status not in (IncidentStatus.RESOLVED, IncidentStatus.CANCELLED)
    ]


@router.get("/{incident_id}", response_model=IncidentOut)
def get_incident(
    incident_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    incident = db.get(Incident, incident_id)
    if incident is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Incident not found")

    if current_user.role == UserRole.USER and incident.reporter_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to view this incident")

    if current_user.role == UserRole.RESPONDER and incident.reporter_id != current_user.id:
        responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
        has_dispatch = (
            responder is not None
            and db.query(Dispatch)
            .filter(Dispatch.incident_id == incident.id, Dispatch.responder_id == responder.id)
            .first()
            is not None
        )
        if not has_dispatch:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not assigned to this incident")

    return incident


@router.get("/{incident_id}/events", response_model=List[IncidentEventOut])
def get_incident_events(
    incident_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    get_incident(incident_id, db, current_user)
    return (
        db.query(IncidentEvent)
        .filter(IncidentEvent.incident_id == incident_id)
        .order_by(IncidentEvent.created_at.asc())
        .all()
    )


@router.patch("/{incident_id}/status", response_model=IncidentOut)
def update_incident_status(
    incident_id: str,
    payload: IncidentStatusUpdateRequest,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    incident = db.get(Incident, incident_id)
    if incident is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Incident not found")

    # RBAC check for status updates
    if current_user.role == UserRole.USER:
        if incident.reporter_id != current_user.id or payload.status != IncidentStatus.CANCELLED:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Users can only cancel their own active incidents.",
            )
    elif current_user.role == UserRole.RESPONDER:
        responder = db.query(Responder).filter(Responder.user_id == current_user.id).first()
        active_dispatch = (
            db.query(Dispatch)
            .filter(
                Dispatch.incident_id == incident.id,
                Dispatch.responder_id == (responder.id if responder else ""),
                Dispatch.status == DispatchStatus.ACCEPTED,
            )
            .first()
        )
        if active_dispatch is None:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only the accepted responder or admin can update incident progress.",
            )

    prev = incident.status
    now = datetime.now(timezone.utc)
    incident.status = payload.status
    if payload.status == IncidentStatus.ARRIVED and incident.acknowledged_at is None:
        incident.acknowledged_at = now
    if payload.status in (IncidentStatus.RESOLVED, IncidentStatus.CANCELLED):
        if payload.status == IncidentStatus.RESOLVED:
            incident.resolved_at = now
        # Free up active responder and complete dispatch
        active_dispatches = (
            db.query(Dispatch)
            .filter(
                Dispatch.incident_id == incident.id,
                Dispatch.status.in_([DispatchStatus.ACCEPTED, DispatchStatus.OFFERED]),
            )
            .all()
        )
        for d in active_dispatches:
            if d.status == DispatchStatus.ACCEPTED:
                d.status = DispatchStatus.COMPLETED if payload.status == IncidentStatus.RESOLVED else DispatchStatus.CANCELLED
                d.completed_at = now
                resp = db.get(Responder, d.responder_id)
                if resp:
                    from app.models.enums import ResponderStatus

                    resp.availability_status = ResponderStatus.AVAILABLE
            else:
                d.status = DispatchStatus.CANCELLED

    db.add(
        IncidentEvent(
            incident_id=incident.id,
            actor_id=current_user.id,
            event_type="status_updated",
            previous_status=prev.value,
            new_status=payload.status.value,
            details={"notes": payload.notes} if payload.notes else None,
        )
    )
    create_and_send_notification(
        db=db,
        user_id=incident.reporter_id,
        incident_id=incident.id,
        title=f"Incident Status: {payload.status.value.replace('_', ' ').title()}",
        body=payload.notes or f"Incident status updated from {prev.value} to {payload.status.value}.",
        payload={"incident_id": incident.id, "status": payload.status.value},
        is_demo=incident.is_demo,
    )
    db.commit()
    db.refresh(incident)

    background_tasks.add_task(
        ws_manager.broadcast_incident_update,
        incident.id,
        "incident_status_updated",
        IncidentOut.model_validate(incident).model_dump(mode="json"),
    )
    return incident


@router.post("/{incident_id}/retry-dispatch", response_model=SOSDeliveryResponse)
def retry_incident_dispatch(
    incident_id: str,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Re-attempt automatic nearest-responder matching for an unassigned active incident."""
    incident = db.get(Incident, incident_id)
    if incident is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Incident not found")
    if current_user.role != UserRole.ADMIN and incident.reporter_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to retry dispatch")
    if incident.status not in (IncidentStatus.REPORTED, IncidentStatus.NO_RESPONDER):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Incident already in progress (status={incident.status.value})",
        )

    dispatch = offer_nearest_responder(db, incident, actor_id=current_user.id)
    responder_user_id = None
    if dispatch:
        resp = db.get(Responder, dispatch.responder_id)
        responder_user_id = resp.user_id if resp else None

    db.commit()
    db.refresh(incident)

    incident_payload = IncidentOut.model_validate(incident).model_dump(mode="json")
    background_tasks.add_task(
        _broadcast_sos_events,
        incident_payload,
        responder_user_id,
        dispatch.responder_id if dispatch else None,
    )

    latest_ml = (
        db.query(MLPrediction)
        .filter(MLPrediction.incident_id == incident.id)
        .order_by(MLPrediction.created_at.desc())
        .first()
    )
    return SOSDeliveryResponse(
        incident=IncidentOut.model_validate(incident),
        deduplicated=False,
        delivery_state="delivered",
        warnings=[] if dispatch else ["No verified available responder nearby yet. Retry or dial 112."],
        advisory_ml=MLPredictionOut.model_validate(latest_ml) if latest_ml else None,
        dispatch_status=incident.status.value,
        assigned_dispatch_id=dispatch.id if dispatch else None,
        assigned_responder_id=dispatch.responder_id if dispatch else None,
    )


@router.post("/{incident_id}/cancel", response_model=IncidentOut)
def cancel_incident(
    incident_id: str,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return update_incident_status(
        incident_id=incident_id,
        payload=IncidentStatusUpdateRequest(status=IncidentStatus.CANCELLED, notes="Cancelled by user/admin"),
        background_tasks=background_tasks,
        db=db,
        current_user=current_user,
    )


@router.post("/{incident_id}/resolve", response_model=IncidentOut)
def resolve_incident(
    incident_id: str,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return update_incident_status(
        incident_id=incident_id,
        payload=IncidentStatusUpdateRequest(status=IncidentStatus.RESOLVED, notes="Marked resolved"),
        background_tasks=background_tasks,
        db=db,
        current_user=current_user,
    )
