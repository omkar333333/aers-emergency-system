from collections import Counter
from typing import Any, Dict

from sqlalchemy.orm import Session

from app.models.enums import DispatchStatus, IncidentStatus, ResponderStatus, VerificationStatus
from app.models.models import Dispatch, Incident, Responder, User


def compute_system_analytics(db: Session) -> Dict[str, Any]:
    """Compute operational analytics: counts, category/severity breakdown, and response times."""
    incidents = db.query(Incident).all()
    responders = db.query(Responder).all()
    dispatches = db.query(Dispatch).all()
    total_users = db.query(User).count()

    category_counts = Counter(i.category.value for i in incidents)
    status_counts = Counter(i.status.value for i in incidents)
    severity_counts = Counter(i.severity.value for i in incidents)

    ack_times_sec = []
    resolution_times_sec = []
    for inc in incidents:
        if inc.acknowledged_at and inc.sos_triggered_at:
            delta = (inc.acknowledged_at - inc.sos_triggered_at).total_seconds()
            if delta >= 0:
                ack_times_sec.append(delta)
        if inc.resolved_at and inc.sos_triggered_at:
            delta = (inc.resolved_at - inc.sos_triggered_at).total_seconds()
            if delta >= 0:
                resolution_times_sec.append(delta)

    accepted_dispatches = [d for d in dispatches if d.status in (DispatchStatus.ACCEPTED, DispatchStatus.COMPLETED)]
    rejected_dispatches = [d for d in dispatches if d.status == DispatchStatus.REJECTED]

    avg_ack_sec = round(sum(ack_times_sec) / len(ack_times_sec), 2) if ack_times_sec else 0.0
    avg_res_sec = round(sum(resolution_times_sec) / len(resolution_times_sec), 2) if resolution_times_sec else 0.0
    avg_eta_sec = (
        round(sum(d.eta_seconds for d in accepted_dispatches) / len(accepted_dispatches), 2)
        if accepted_dispatches
        else 0.0
    )

    heatmap_points = [
        {
            "id": inc.id,
            "latitude": inc.latitude,
            "longitude": inc.longitude,
            "category": inc.category.value,
            "severity": inc.severity.value,
            "status": inc.status.value,
            "weight": {"low": 0.4, "medium": 0.7, "high": 1.0, "critical": 1.4}.get(inc.severity.value, 1.0),
        }
        for inc in incidents
    ]

    return {
        "summary": {
            "total_users": total_users,
            "total_incidents": len(incidents),
            "active_incidents": sum(
                1
                for i in incidents
                if i.status not in (IncidentStatus.RESOLVED, IncidentStatus.CANCELLED)
            ),
            "resolved_incidents": status_counts.get(IncidentStatus.RESOLVED.value, 0),
            "no_responder_incidents": status_counts.get(IncidentStatus.NO_RESPONDER.value, 0),
            "total_responders": len(responders),
            "verified_responders": sum(
                1 for r in responders if r.verification_status == VerificationStatus.VERIFIED
            ),
            "available_responders": sum(
                1
                for r in responders
                if r.verification_status == VerificationStatus.VERIFIED
                and r.availability_status == ResponderStatus.AVAILABLE
            ),
            "total_dispatches": len(dispatches),
            "accepted_dispatches": len(accepted_dispatches),
            "rejected_dispatches": len(rejected_dispatches),
        },
        "response_time_metrics": {
            "avg_acknowledgement_seconds": avg_ack_sec,
            "avg_resolution_seconds": avg_res_sec,
            "avg_predicted_eta_seconds": avg_eta_sec,
            "measured_acknowledgements": len(ack_times_sec),
            "measured_resolutions": len(resolution_times_sec),
        },
        "breakdowns": {
            "by_category": dict(category_counts),
            "by_status": dict(status_counts),
            "by_severity": dict(severity_counts),
        },
        "heatmap_points": heatmap_points,
    }
