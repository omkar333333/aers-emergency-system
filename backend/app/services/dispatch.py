from datetime import datetime, timezone
from typing import Optional

from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.enums import (
    DispatchStatus,
    EmergencyCategory,
    IncidentStatus,
    ResponderStatus,
)
from app.models.models import Dispatch, Incident, IncidentEvent, Responder
from app.services.geo import find_nearby_verified_responders
from app.services.notifications import create_and_send_notification

CATEGORY_TO_RESPONDER_TYPE = {
    EmergencyCategory.MEDICAL: "ambulance",
    EmergencyCategory.ACCIDENT: "ambulance",
    EmergencyCategory.FIRE: "fire",
    EmergencyCategory.PERSONAL_SAFETY: "police",
    EmergencyCategory.NATURAL_DISASTER: "rescue",
    EmergencyCategory.OTHER: "ambulance",
}


def offer_nearest_responder(
    db: Session,
    incident: Incident,
    actor_id: Optional[str] = None,
    preferred_responder_id: Optional[str] = None,
) -> Optional[Dispatch]:
    """
    Offer the incident to the nearest verified available responder who has not yet
    rejected/been offered this incident. Marks incident as `no_responder` if none found.
    """
    settings = get_settings()
    existing_dispatches = (
        db.query(Dispatch).filter(Dispatch.incident_id == incident.id).all()
    )
    if len(existing_dispatches) >= settings.MAX_DISPATCH_ATTEMPTS and not preferred_responder_id:
        incident.status = IncidentStatus.NO_RESPONDER
        db.add(
            IncidentEvent(
                incident_id=incident.id,
                actor_id=actor_id,
                event_type="dispatch_exhausted",
                previous_status=IncidentStatus.DISPATCHING.value,
                new_status=IncidentStatus.NO_RESPONDER.value,
                details={"reason": "Max dispatch attempts reached"},
            )
        )
        return None

    exclude_ids = {
        d.responder_id
        for d in existing_dispatches
        if d.status in (DispatchStatus.REJECTED, DispatchStatus.OFFERED, DispatchStatus.EXPIRED)
    }

    selected_responder: Optional[Responder] = None
    distance_m = 0.0
    eta_sec = 60

    if preferred_responder_id:
        candidate = db.get(Responder, preferred_responder_id)
        if candidate and candidate.availability_status == ResponderStatus.AVAILABLE:
            from app.services.geo import estimate_eta_seconds, haversine_distance_meters

            lat = candidate.current_latitude or incident.latitude
            lon = candidate.current_longitude or incident.longitude
            distance_m = haversine_distance_meters(incident.latitude, incident.longitude, lat, lon)
            eta_sec = estimate_eta_seconds(distance_m)
            selected_responder = candidate

    if selected_responder is None:
        preferred_type = CATEGORY_TO_RESPONDER_TYPE.get(incident.category, "ambulance")
        nearby = find_nearby_verified_responders(
            db,
            latitude=incident.latitude,
            longitude=incident.longitude,
            radius_meters=settings.DEFAULT_SEARCH_RADIUS_METERS,
            exclude_responder_ids=exclude_ids,
            preferred_type=preferred_type,
            limit=5,
        )
        if not nearby:
            # Expand radius to 50 km fallback before declaring no_responder
            nearby = find_nearby_verified_responders(
                db,
                latitude=incident.latitude,
                longitude=incident.longitude,
                radius_meters=50000.0,
                exclude_responder_ids=exclude_ids,
                preferred_type=preferred_type,
                limit=5,
            )
        if nearby:
            selected_responder, distance_m, eta_sec = nearby[0]

    if selected_responder is None:
        prev = incident.status.value
        incident.status = IncidentStatus.NO_RESPONDER
        db.add(
            IncidentEvent(
                incident_id=incident.id,
                actor_id=actor_id,
                event_type="no_responder_available",
                previous_status=prev,
                new_status=IncidentStatus.NO_RESPONDER.value,
                details={"excluded_count": len(exclude_ids)},
            )
        )
        create_and_send_notification(
            db=db,
            user_id=incident.reporter_id,
            incident_id=incident.id,
            title="No Responder Currently Available",
            body=(
                "No verified responder is currently available nearby. "
                "Please call 112 (India emergency) directly if this is a real emergency."
            ),
            payload={"incident_id": incident.id, "status": IncidentStatus.NO_RESPONDER.value},
            is_demo=incident.is_demo,
        )
        return None

    now = datetime.now(timezone.utc)
    attempt_num = len(existing_dispatches) + 1
    dispatch = Dispatch(
        incident_id=incident.id,
        responder_id=selected_responder.id,
        status=DispatchStatus.OFFERED,
        distance_meters=round(distance_m, 2),
        eta_seconds=eta_sec,
        attempt_number=attempt_num,
        offered_at=now,
    )
    db.add(dispatch)
    prev_status = incident.status.value
    incident.status = IncidentStatus.DISPATCHING

    db.add(
        IncidentEvent(
            incident_id=incident.id,
            actor_id=actor_id,
            event_type="dispatch_offered",
            previous_status=prev_status,
            new_status=IncidentStatus.DISPATCHING.value,
            details={
                "responder_id": selected_responder.id,
                "distance_meters": round(distance_m, 2),
                "eta_seconds": eta_sec,
                "attempt_number": attempt_num,
                "is_simulated": selected_responder.is_simulated,
            },
        )
    )

    create_and_send_notification(
        db=db,
        user_id=selected_responder.user_id,
        incident_id=incident.id,
        title=f"SOS Dispatch Offer: {incident.category.value.upper()}",
        body=f"{incident.title} ({round(distance_m / 1000, 2)} km away, ETA {max(1, eta_sec // 60)} min)",
        payload={
            "incident_id": incident.id,
            "category": incident.category.value,
            "severity": incident.severity.value,
            "latitude": incident.latitude,
            "longitude": incident.longitude,
        },
        is_demo=incident.is_demo or selected_responder.is_simulated,
    )
    return dispatch
