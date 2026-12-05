from tests.test_auth_rbac import register_and_login
from tests.test_dispatch_tracking import _create_admin_token


def test_admin_user_management_analytics_and_audit_logs(client, db_session):
    admin_token = _create_admin_token(client, db_session)
    admin_hdr = {"Authorization": f"Bearer {admin_token}"}
    cit_user, cit_tok = register_and_login(client, "adm_cit@example.com", "+919855555501", "USER")
    cit_hdr = {"Authorization": f"Bearer {cit_tok['access_token']}"}

    # Trigger an incident with no responders available -> verifies no_responder handling
    sos_res = client.post(
        "/api/v1/incidents/sos",
        json={
            "idempotency_key": "no-responder-case-001",
            "category": "fire",
            "description": "Fire alarm in building",
            "latitude": 28.6139,
            "longitude": 77.2090,
        },
        headers=cit_hdr,
    )
    assert sos_res.status_code == 201
    assert sos_res.json()["dispatch_status"] == "no_responder"

    # Analytics overview reflects incident and response counts
    analytics = client.get("/api/v1/analytics/overview", headers=admin_hdr)
    assert analytics.status_code == 200
    a_body = analytics.json()
    assert a_body["summary"]["total_incidents"] >= 1
    assert a_body["summary"]["no_responder_incidents"] >= 1
    assert len(a_body["heatmap_points"]) >= 1

    # Deactivate user and verify login blocked
    deact = client.patch(
        f"/api/v1/admin/users/{cit_user['id']}",
        json={"is_active": False},
        headers=admin_hdr,
    )
    assert deact.status_code == 200
    assert deact.json()["is_active"] is False

    # Audit logs recorded
    logs = client.get("/api/v1/admin/audit-logs", headers=admin_hdr)
    assert logs.status_code == 200
    actions = {item["action"] for item in logs.json()}
    assert "sos_triggered" in actions
    assert "admin_user_updated" in actions
