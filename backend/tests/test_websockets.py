import pytest
from starlette.websockets import WebSocketDisconnect

from tests.test_auth_rbac import register_and_login
from tests.test_dispatch_tracking import _create_admin_token


def test_websocket_auth_and_rooms(client, db_session):
    admin_token = _create_admin_token(client, db_session)
    _, cit_tok = register_and_login(client, "ws_cit@example.com", "+919844444401", "USER")
    _, other_tok = register_and_login(client, "ws_other@example.com", "+919844444402", "USER")

    sos = client.post(
        "/api/v1/incidents/sos",
        json={
            "idempotency_key": "ws-test-sos-0001",
            "category": "medical",
            "latitude": 28.6315,
            "longitude": 77.2167,
            "auto_dispatch": False,
        },
        headers={"Authorization": f"Bearer {cit_tok['access_token']}"},
    )
    assert sos.status_code == 201
    inc_id = sos.json()["incident"]["id"]

    # Unauthenticated WebSocket rejected
    with pytest.raises(WebSocketDisconnect):
        with client.websocket_connect(f"/api/v1/ws/incidents/{inc_id}?token=invalid"):
            pass

    # Unauthorized user rejected from another citizen's incident room
    with pytest.raises(WebSocketDisconnect):
        with client.websocket_connect(
            f"/api/v1/ws/incidents/{inc_id}?token={other_tok['access_token']}"
        ):
            pass

    # Authenticated reporter connects to incident room and exchanges ping/pong
    with client.websocket_connect(
        f"/api/v1/ws/incidents/{inc_id}?token={cit_tok['access_token']}"
    ) as ws:
        hello = ws.receive_json()
        assert hello["event"] == "connected"
        ws.send_text("ping")
        pong = ws.receive_json()
        assert pong["event"] == "pong"

    # Non-admin rejected from admin monitoring WS
    with pytest.raises(WebSocketDisconnect):
        with client.websocket_connect(
            f"/api/v1/ws/admin/monitoring?token={cit_tok['access_token']}"
        ):
            pass

    # Admin connects cleanly
    with client.websocket_connect(
        f"/api/v1/ws/admin/monitoring?token={admin_token}"
    ) as aws:
        hello = aws.receive_json()
        assert hello["room"] == "admin:monitoring"
