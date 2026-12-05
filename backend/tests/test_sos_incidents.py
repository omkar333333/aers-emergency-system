from datetime import datetime, timedelta, timezone

from tests.test_auth_rbac import register_and_login


def test_sos_idempotency_gps_warnings_and_duplicate_guard(client):
    _, tok = register_and_login(client, "sos_user@example.com", "+919811111111")
    headers = {"Authorization": f"Bearer {tok['access_token']}"}

    stale_time = (datetime.now(timezone.utc) - timedelta(minutes=10)).isoformat()
    sos_payload = {
        "idempotency_key": "offline-queue-uuid-0001",
        "category": "medical",
        "title": "Severe chest pain",
        "description": "Person collapsed with chest pain and shortness of breath",
        "latitude": 28.6315,
        "longitude": 77.2167,
        "accuracy_meters": 320.0,
        "location_captured_at": stale_time,
    }
    res1 = client.post("/api/v1/incidents/sos", json=sos_payload, headers=headers)
    assert res1.status_code == 201, res1.text
    body1 = res1.json()
    assert body1["deduplicated"] is False
    assert body1["delivery_state"] == "delivered"
    assert body1["incident"]["is_low_accuracy"] is True
    assert body1["incident"]["is_location_stale"] is True
    assert body1["advisory_ml"]["is_advisory_only"] is True
    assert "112" in body1["manual_fallback_notice"]
    assert len(body1["warnings"]) >= 2

    # Same idempotency key (offline retry) returns existing incident without duplicating
    res_retry = client.post("/api/v1/incidents/sos", json=sos_payload, headers=headers)
    assert res_retry.status_code == 201
    body_retry = res_retry.json()
    assert body_retry["deduplicated"] is True
    assert body_retry["incident"]["id"] == body1["incident"]["id"]

    # Different idempotency key within 30s with same active category also prevented
    sos_dup = dict(sos_payload)
    sos_dup["idempotency_key"] = "offline-queue-uuid-0002"
    res_dup = client.post("/api/v1/incidents/sos", json=sos_dup, headers=headers)
    assert res_dup.status_code == 201
    assert res_dup.json()["deduplicated"] is True
    assert res_dup.json()["incident"]["id"] == body1["incident"]["id"]


def test_sos_invalid_gps_rejected_and_rate_limiting(client):
    _, tok = register_and_login(client, "ratelimit@example.com", "+919811111112")
    headers = {"Authorization": f"Bearer {tok['access_token']}"}

    bad = client.post(
        "/api/v1/incidents/sos",
        json={
            "idempotency_key": "bad-gps-001",
            "category": "fire",
            "latitude": 145.0,
            "longitude": 77.0,
        },
        headers=headers,
    )
    assert bad.status_code == 422

    # Trigger rate limit (limit is 10 per minute in test env)
    for idx in range(10):
        r = client.post(
            "/api/v1/incidents/sos",
            json={
                "idempotency_key": f"rate-test-{idx}-abcdef",
                "category": "other",
                "latitude": 28.61,
                "longitude": 77.21,
                "auto_dispatch": False,
            },
            headers=headers,
        )
        assert r.status_code == 201

    limited = client.post(
        "/api/v1/incidents/sos",
        json={
            "idempotency_key": "rate-test-overflow-abcdef",
            "category": "other",
            "latitude": 28.61,
            "longitude": 77.21,
        },
        headers=headers,
    )
    assert limited.status_code == 429
