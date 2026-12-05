from datetime import timedelta

from app.core.security import create_access_token, hash_password
from app.models.enums import UserRole
from app.models.models import User


def register_and_login(client, email: str, phone: str, role: str = "USER", extra: dict | None = None):
    payload = {
        "email": email,
        "phone": phone,
        "full_name": f"Test {role}",
        "password": "Password@123",
        "role": role,
        "location_consent_granted": True,
    }
    if extra:
        payload.update(extra)
    reg = client.post("/api/v1/auth/register", json=payload)
    assert reg.status_code == 201, reg.text
    login = client.post("/api/v1/auth/login", json={"email": email, "password": "Password@123"})
    assert login.status_code == 200, login.text
    return reg.json(), login.json()


def test_public_admin_registration_blocked(client):
    resp = client.post(
        "/api/v1/auth/register",
        json={
            "email": "evil@example.com",
            "phone": "+919800000001",
            "full_name": "Evil Admin",
            "password": "Password@123",
            "role": "ADMIN",
        },
    )
    assert resp.status_code == 403


def test_register_login_refresh_and_expired_token(client):
    user, tokens = register_and_login(client, "citizen1@example.com", "+919800000010")
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}

    me = client.get("/api/v1/auth/me", headers=headers)
    assert me.status_code == 200
    assert me.json()["email"] == "citizen1@example.com"
    assert me.json()["role"] == "USER"

    ref = client.post("/api/v1/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert ref.status_code == 200
    assert ref.json()["access_token"]

    expired = create_access_token(
        subject=user["id"],
        role="USER",
        expires_delta=timedelta(seconds=-10),
    )
    bad = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {expired}"})
    assert bad.status_code == 401


def test_demo_local_domain_email_accepted(client):
    user, tokens = register_and_login(client, "citizen@demo.ers.local", "+919900000088")
    assert user["email"] == "citizen@demo.ers.local"
    me = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {tokens['access_token']}"})
    assert me.status_code == 200
    assert me.json()["email"] == "citizen@demo.ers.local"


def test_strict_rbac_isolation(client, db_session):
    _, citizen_tok = register_and_login(client, "c1@example.com", "+919800000020", "USER")
    _, resp_tok = register_and_login(
        client,
        "r1@example.com",
        "+919800000021",
        "RESPONDER",
        extra={
            "responder_type": "ambulance",
            "badge_or_license_no": "LIC-901",
            "organization": "City EMS",
        },
    )
    admin = User(
        email="admin1@example.com",
        phone="+919800000022",
        full_name="Admin User",
        password_hash=hash_password("AdminPass@123"),
        role=UserRole.ADMIN,
    )
    db_session.add(admin)
    db_session.commit()
    admin_tok = client.post(
        "/api/v1/auth/login", json={"email": "admin1@example.com", "password": "AdminPass@123"}
    ).json()

    # Citizen cannot access admin analytics or responder endpoints
    assert (
        client.get(
            "/api/v1/analytics/overview",
            headers={"Authorization": f"Bearer {citizen_tok['access_token']}"},
        ).status_code
        == 403
    )
    assert (
        client.get(
            "/api/v1/dispatch/me",
            headers={"Authorization": f"Bearer {citizen_tok['access_token']}"},
        ).status_code
        == 403
    )

    # Responder cannot access admin endpoints
    assert (
        client.get(
            "/api/v1/admin/users",
            headers={"Authorization": f"Bearer {resp_tok['access_token']}"},
        ).status_code
        == 403
    )

    # Admin can access admin endpoints
    assert (
        client.get(
            "/api/v1/admin/users",
            headers={"Authorization": f"Bearer {admin_tok['access_token']}"},
        ).status_code
        == 200
    )
