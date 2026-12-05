from app.core.security import hash_password
from app.models.enums import UserRole
from app.models.models import User
from tests.test_auth_rbac import register_and_login


def _create_admin_token(client, db_session):
    admin = User(
        email="dispatch_admin@example.com",
        phone="+919822222200",
        full_name="Dispatch Admin",
        password_hash=hash_password("AdminPass@123"),
        role=UserRole.ADMIN,
    )
    db_session.add(admin)
    db_session.commit()
    return client.post(
        "/api/v1/auth/login",
        json={"email": "dispatch_admin@example.com", "password": "AdminPass@123"},
    ).json()["access_token"]


def test_responder_verification_dispatch_reject_fallback_and_tracking(client, db_session):
    admin_token = _create_admin_token(client, db_session)
    admin_hdr = {"Authorization": f"Bearer {admin_token}"}

    _, cit_tok = register_and_login(client, "cit_d@example.com", "+919822222201", "USER")
    cit_hdr = {"Authorization": f"Bearer {cit_tok['access_token']}"}

    _, r1_tok = register_and_login(
        client,
        "resp1@example.com",
        "+919822222202",
        "RESPONDER",
        extra={"responder_type": "ambulance", "badge_or_license_no": "A-101", "organization": "EMS 1"},
    )
    r1_hdr = {"Authorization": f"Bearer {r1_tok['access_token']}"}

    _, r2_tok = register_and_login(
        client,
        "resp2@example.com",
        "+919822222203",
        "RESPONDER",
        extra={"responder_type": "ambulance", "badge_or_license_no": "A-102", "organization": "EMS 2"},
    )
    r2_hdr = {"Authorization": f"Bearer {r2_tok['access_token']}"}

    # Unverified responder cannot go online
    unverified_toggle = client.patch(
        "/api/v1/responders/me/availability",
        json={"availability_status": "available"},
        headers=r1_hdr,
    )
    assert unverified_toggle.status_code == 403

    r1_id = client.get("/api/v1/responders/me", headers=r1_hdr).json()["id"]
    r2_id = client.get("/api/v1/responders/me", headers=r2_hdr).json()["id"]

    # Admin verifies both responders
    assert (
        client.patch(
            f"/api/v1/admin/responders/{r1_id}/verify",
            json={"verification_status": "verified"},
            headers=admin_hdr,
        ).status_code
        == 200
    )
    assert (
        client.patch(
            f"/api/v1/admin/responders/{r2_id}/verify",
            json={"verification_status": "verified"},
            headers=admin_hdr,
        ).status_code
        == 200
    )

    # Set r1 closer (100m away) and r2 slightly further (1.5km away), both available
    client.post(
        "/api/v1/responders/me/location",
        json={"latitude": 28.6320, "longitude": 77.2170},
        headers=r1_hdr,
    )
    client.patch(
        "/api/v1/responders/me/availability",
        json={"availability_status": "available"},
        headers=r1_hdr,
    )
    client.post(
        "/api/v1/responders/me/location",
        json={"latitude": 28.6420, "longitude": 77.2250},
        headers=r2_hdr,
    )
    client.patch(
        "/api/v1/responders/me/availability",
        json={"availability_status": "available"},
        headers=r2_hdr,
    )

    # Trigger SOS -> should offer to nearest responder r1
    sos_res = client.post(
        "/api/v1/incidents/sos",
        json={
            "idempotency_key": "dispatch-flow-001",
            "category": "medical",
            "description": "Heart attack at metro station",
            "latitude": 28.6315,
            "longitude": 77.2167,
        },
        headers=cit_hdr,
    )
    assert sos_res.status_code == 201
    sos_body = sos_res.json()
    inc_id = sos_body["incident"]["id"]
    assert sos_body["assigned_responder_id"] == r1_id

    # Even before a new breadcrumb is posted, tracking returns the offered responder's initial coordinates
    initial_track = client.get(f"/api/v1/responders/incident/{inc_id}/track", headers=cit_hdr)
    assert initial_track.status_code == 200
    assert len(initial_track.json()) == 1
    assert initial_track.json()[0]["responder_id"] == r1_id

    # r1 rejects -> automatic fallback re-dispatch to r2
    r1_dispatches = client.get("/api/v1/dispatch/me", headers=r1_hdr).json()
    assert len(r1_dispatches) == 1
    assert r1_dispatches[0]["incident_title"] is not None
    assert r1_dispatches[0]["incident_category"] == "medical"
    assert r1_dispatches[0]["incident_latitude"] == 28.6315
    rej = client.post(
        f"/api/v1/dispatch/{r1_dispatches[0]['id']}/reject",
        json={"reason": "Vehicle fuel low"},
        headers=r1_hdr,
    )
    assert rej.status_code == 200

    # r2 receives fallback offer and accepts
    r2_dispatches = client.get("/api/v1/dispatch/me", headers=r2_hdr).json()
    assert len(r2_dispatches) == 1
    acc = client.post(f"/api/v1/dispatch/{r2_dispatches[0]['id']}/accept", headers=r2_hdr)
    assert acc.status_code == 200
    assert acc.json()["status"] == "accepted"

    # r2 streams live location without explicit incident_id (auto-linked to active accepted dispatch) and resolves incident
    track_post = client.post(
        "/api/v1/responders/me/location",
        json={"latitude": 28.6350, "longitude": 77.2200, "speed_mps": 12.0},
        headers=r2_hdr,
    )
    assert track_post.status_code == 200
    track_hist = client.get(f"/api/v1/responders/incident/{inc_id}/track", headers=cit_hdr)
    assert track_hist.status_code == 200
    assert len(track_hist.json()) == 1
    assert track_hist.json()[0]["is_stale"] is False
    assert track_hist.json()[0]["organization"] == "EMS 2"

    # Unrelated citizen cannot read tracking coordinates (403 RBAC)
    _, outsider_tok = register_and_login(client, "outsider@example.com", "+919822222299", "USER")
    outsider_track = client.get(
        f"/api/v1/responders/incident/{inc_id}/track",
        headers={"Authorization": f"Bearer {outsider_tok['access_token']}"},
    )
    assert outsider_track.status_code == 403

    res_status = client.patch(
        f"/api/v1/incidents/{inc_id}/status",
        json={"status": "resolved", "notes": "Patient stabilized and handed to ER"},
        headers=r2_hdr,
    )
    assert res_status.status_code == 200
    assert res_status.json()["status"] == "resolved"


def test_retry_dispatch_after_responder_goes_online(client, db_session):
    admin_token = _create_admin_token(client, db_session)
    admin_hdr = {"Authorization": f"Bearer {admin_token}"}

    _, cit_tok = register_and_login(client, "cit_retry@example.com", "+919833333301", "USER")
    cit_hdr = {"Authorization": f"Bearer {cit_tok['access_token']}"}

    # No responder online initially -> no_responder
    sos_res = client.post(
        "/api/v1/incidents/sos",
        json={
            "idempotency_key": "retry-flow-001",
            "category": "fire",
            "latitude": 18.5769,
            "longitude": 73.7799,
        },
        headers=cit_hdr,
    )
    assert sos_res.status_code == 201
    inc_id = sos_res.json()["incident"]["id"]
    assert sos_res.json()["dispatch_status"] == "no_responder"

    # Fire responder verifies and goes online in Pune
    _, resp_tok = register_and_login(
        client,
        "resp_retry@example.com",
        "+919833333302",
        "RESPONDER",
        extra={"responder_type": "fire", "badge_or_license_no": "F-202", "organization": "Pune Fire"},
    )
    resp_hdr = {"Authorization": f"Bearer {resp_tok['access_token']}"}
    resp_id = client.get("/api/v1/responders/me", headers=resp_hdr).json()["id"]
    client.patch(
        f"/api/v1/admin/responders/{resp_id}/verify",
        json={"verification_status": "verified"},
        headers=admin_hdr,
    )
    client.post(
        "/api/v1/responders/me/location",
        json={"latitude": 18.5800, "longitude": 73.7820},
        headers=resp_hdr,
    )
    client.patch(
        "/api/v1/responders/me/availability",
        json={"availability_status": "available"},
        headers=resp_hdr,
    )

    retry = client.post(f"/api/v1/incidents/{inc_id}/retry-dispatch", headers=cit_hdr)
    assert retry.status_code == 200
    assert retry.json()["dispatch_status"] == "dispatching"
    assert retry.json()["assigned_responder_id"] == resp_id
