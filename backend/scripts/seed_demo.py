"""
Seed Demo Mode data: citizen user, verified simulated responders, admin account,
emergency contacts, and sample historical incidents for academic evaluation.
"""

from datetime import datetime, timedelta, timezone

from app.core.security import hash_password
from app.db.base import Base
from app.db.session import SessionLocal, engine
from app.models.enums import (
    EmergencyCategory,
    IncidentStatus,
    ResponderStatus,
    SeverityLevel,
    UserRole,
    VerificationStatus,
)
from app.models.models import (
    EmergencyContact,
    Incident,
    IncidentEvent,
    Responder,
    User,
    make_wkt_point,
)


def seed_demo_data() -> None:
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        if db.query(User).filter(User.email == "admin@demo.ers.local").first():
            print("Demo data already seeded.")
            return

        now = datetime.now(timezone.utc)

        admin = User(
            email="admin@demo.ers.local",
            phone="+919900000001",
            full_name="System Admin (Demo)",
            password_hash=hash_password("Admin@12345"),
            role=UserRole.ADMIN,
            location_consent_granted=True,
            location_consent_updated_at=now,
        )
        citizen = User(
            email="citizen@demo.ers.local",
            phone="+919900000002",
            full_name="Aarav Sharma (Demo Citizen)",
            password_hash=hash_password("Citizen@12345"),
            role=UserRole.USER,
            location_consent_granted=True,
            location_consent_updated_at=now,
            blood_group="O+",
            medical_notes="No known drug allergies (Demo)",
        )
        db.add_all([admin, citizen])
        db.flush()

        db.add(
            EmergencyContact(
                user_id=citizen.id,
                name="Priya Sharma",
                phone="+919900000099",
                relationship_label="Sister",
                priority=1,
                notify_on_sos=True,
            )
        )

        demo_responders = [
            ("ambulance@demo.ers.local", "+919900000010", "Ambulance Unit A1 (Sim)", "ambulance", "AMB-SIM-01", "Demo Medical Response", 28.6320, 77.2190),
            ("police@demo.ers.local", "+919900000011", "Patrol Unit P1 (Sim)", "police", "POL-SIM-01", "Demo City Patrol", 28.6285, 77.2110),
            ("fire@demo.ers.local", "+919900000012", "Fire Tender F1 (Sim)", "fire", "FIR-SIM-01", "Demo Fire Station", 28.5675, 77.2120),
        ]

        for email, phone, name, r_type, badge, org, lat, lon in demo_responders:
            u = User(
                email=email,
                phone=phone,
                full_name=name,
                password_hash=hash_password("Responder@12345"),
                role=UserRole.RESPONDER,
                location_consent_granted=True,
                location_consent_updated_at=now,
            )
            db.add(u)
            db.flush()
            db.add(
                Responder(
                    user_id=u.id,
                    responder_type=r_type,
                    badge_or_license_no=badge,
                    organization=org,
                    verification_status=VerificationStatus.VERIFIED,
                    verified_by=admin.id,
                    verified_at=now,
                    availability_status=ResponderStatus.AVAILABLE,
                    current_latitude=lat,
                    current_longitude=lon,
                    current_location_geog=make_wkt_point(lat, lon),
                    last_location_at=now,
                    is_simulated=True,
                )
            )

        sample_incidents = [
            (EmergencyCategory.MEDICAL, SeverityLevel.CRITICAL, IncidentStatus.RESOLVED, "Cardiac chest pain near metro", 28.6315, 77.2167, 45, 520),
            (EmergencyCategory.ACCIDENT, SeverityLevel.HIGH, IncidentStatus.RESOLVED, "Two-wheeler collision on ring road", 28.5672, 77.2100, 62, 680),
            (EmergencyCategory.FIRE, SeverityLevel.HIGH, IncidentStatus.RESOLVED, "Transformer sparks near market lane", 28.5355, 77.3910, 50, 740),
        ]
        for idx, (cat, sev, st, title, lat, lon, ack_s, res_s) in enumerate(sample_incidents, start=1):
            t0 = now - timedelta(hours=idx * 3)
            inc = Incident(
                reporter_id=citizen.id,
                idempotency_key=f"demo-seed-incident-{idx}",
                category=cat,
                user_selected_category=cat,
                status=st,
                severity=sev,
                title=title,
                description=title,
                latitude=lat,
                longitude=lon,
                location_geog=make_wkt_point(lat, lon),
                accuracy_meters=12.0,
                location_captured_at=t0,
                is_demo=True,
                sos_triggered_at=t0,
                acknowledged_at=t0 + timedelta(seconds=ack_s),
                resolved_at=t0 + timedelta(seconds=res_s),
            )
            db.add(inc)
            db.flush()
            db.add(
                IncidentEvent(
                    incident_id=inc.id,
                    actor_id=citizen.id,
                    event_type="demo_seeded",
                    new_status=st.value,
                )
            )

        db.commit()
        print("Seeded demo accounts, simulated responders, and sample incidents.")
    finally:
        db.close()


if __name__ == "__main__":
    seed_demo_data()
