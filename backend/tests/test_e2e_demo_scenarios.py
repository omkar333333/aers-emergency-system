from tests.test_auth_rbac import register_and_login
from tests.test_dispatch_tracking import _create_admin_token


def test_full_end_to_end_demo_scenario(client, db_session):
    """
    End-to-end academic demo lifecycle:
    1. Citizen registers, adds emergency contact, registers FCM device token.
    2. Responder registers and is verified by Admin, shares GPS, goes available.
    3. Citizen triggers SOS -> advisory ML runs -> responder offered -> accepts -> en_route -> arrived -> resolved.
    4. Notifications, incident timeline events, and analytics reflect complete flow.
    """
    admin_token = _create_admin_token(client, db_session)
    admin_hdr = {"Authorization": f"Bearer {admin_token}"}

    _, cit_tok = register_and_login(client, "e2e_cit@example.com", "+919866666601", "USER")
    cit_hdr = {"Authorization": f"Bearer {cit_tok['access_token']}"}

    c_res = client.post(
        "/api/v1/users/me/contacts",
        json={
            "name": "Mother",
            "phone": "+919866666699",
            "relationship_label": "Parent",
            "priority": 1,
            "notify_on_sos": True,
        },
        headers=cit_hdr,
    )
    assert c_res.status_code == 201

    tok_res = client.post(
        "/api/v1/users/me/device-tokens",
        json={"token": "demo-fcm-token-android-123456", "platform": "android"},
        headers=cit_hdr,
    )
    assert tok_res.status_code == 201

    _, resp_tok = register_and_login(
        client,
        "e2e_resp@example.com",
        "+919866666602",
        "RESPONDER",
        extra={"responder_type": "police", "badge_or_license_no": "POL-77", "organization": "Demo PCR"},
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
        json={"latitude": 28.6300, "longitude": 77.2150},
        headers=resp_hdr,
    )
    client.patch(
        "/api/v1/responders/me/availability",
        json={"availability_status": "available"},
        headers=resp_hdr,
    )

    sos = client.post(
        "/api/v1/incidents/sos",
        json={
            "idempotency_key": "e2e-demo-sos-0001",
            "category": "personal_safety",
            "description": "Being stalked outside metro station late night",
            "latitude": 28.6315,
            "longitude": 77.2167,
            "accuracy_meters": 10.0,
            "is_demo": True,
        },
        headers=cit_hdr,
    )
    assert sos.status_code == 201
    inc_id = sos.json()["incident"]["id"]
    disp_id = sos.json()["assigned_dispatch_id"]
    assert disp_id is not None

    # Responder accepts and progresses status
    assert client.post(f"/api/v1/dispatch/{disp_id}/accept", headers=resp_hdr).status_code == 200
    assert (
        client.patch(
            f"/api/v1/incidents/{inc_id}/status",
            json={"status": "en_route", "notes": "PCR dispatched"},
            headers=resp_hdr,
        ).status_code
        == 200
    )
    assert (
        client.patch(
            f"/api/v1/incidents/{inc_id}/status",
            json={"status": "arrived", "notes": "Reached citizen"},
            headers=resp_hdr,
        ).status_code
        == 200
    )
    assert (
        client.patch(
            f"/api/v1/incidents/{inc_id}/status",
            json={"status": "resolved", "notes": "Citizen safe"},
            headers=resp_hdr,
        ).status_code
        == 200
    )

    events = client.get(f"/api/v1/incidents/{inc_id}/events", headers=cit_hdr).json()
    event_types = [e["event_type"] for e in events]
    assert "sos_created" in event_types
    assert "emergency_contacts_notified" in event_types
    assert "dispatch_offered" in event_types
    assert "dispatch_accepted" in event_types
    assert "status_updated" in event_types

    notifs = client.get("/api/v1/notifications", headers=cit_hdr).json()
    assert len(notifs) >= 2
    assert client.patch(f"/api/v1/notifications/{notifs[0]['id']}/read", headers=cit_hdr).status_code == 200
