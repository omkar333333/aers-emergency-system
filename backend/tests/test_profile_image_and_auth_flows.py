from io import BytesIO
from PIL import Image

from tests.test_auth_rbac import register_and_login
from tests.test_dispatch_tracking import _create_admin_token


def _make_jpeg_bytes(color=(220, 40, 40), size=(64, 64)) -> bytes:
    buf = BytesIO()
    Image.new("RGB", size, color).save(buf, format="JPEG")
    return buf.getvalue()


def test_profile_image_upload_replace_delete_and_validation(client):
    _, tok = register_and_login(client, "img_user@example.com", "+919877777701")
    headers = {"Authorization": f"Bearer {tok['access_token']}"}

    # Unsupported MIME type rejected (415)
    bad_mime = client.post(
        "/api/v1/users/me/profile-image",
        files={"file": ("evil.txt", b"hello", "text/plain")},
        headers=headers,
    )
    assert bad_mime.status_code == 415

    # Valid JPEG upload succeeds
    img1 = _make_jpeg_bytes((200, 10, 10))
    up1 = client.post(
        "/api/v1/users/me/profile-image",
        files={"file": ("avatar.jpg", img1, "image/jpeg")},
        headers=headers,
    )
    assert up1.status_code == 200, up1.text
    url1 = up1.json()["profile_image_url"]
    assert url1 and url1.startswith("/api/v1/users/profile-image/")

    # Image is retrievable
    fetched = client.get(url1)
    assert fetched.status_code == 200
    assert fetched.headers["content-type"] == "image/jpeg"

    # Failed replacement (corrupt bytes) preserves old image
    bad_replace = client.post(
        "/api/v1/users/me/profile-image",
        files={"file": ("broken.jpg", b"not-a-valid-jpeg", "image/jpeg")},
        headers=headers,
    )
    assert bad_replace.status_code == 400
    assert client.get("/api/v1/users/me", headers=headers).json()["profile_image_url"] == url1

    # Valid replacement updates URL and cleans up old image
    img2 = _make_jpeg_bytes((10, 120, 200))
    up2 = client.post(
        "/api/v1/users/me/profile-image",
        files={"file": ("avatar2.jpg", img2, "image/jpeg")},
        headers=headers,
    )
    assert up2.status_code == 200
    url2 = up2.json()["profile_image_url"]
    assert url2 != url1
    assert client.get(url1).status_code == 404
    assert client.get(url2).status_code == 200

    # Delete removes image
    del_res = client.delete("/api/v1/users/me/profile-image", headers=headers)
    assert del_res.status_code == 200
    assert del_res.json()["profile_image_url"] is None
    assert client.get(url2).status_code == 404


def test_forgot_password_reset_and_api_aliases(client, db_session):
    admin_tok = _create_admin_token(client, db_session)
    admin_hdr = {"Authorization": f"Bearer {admin_tok}"}
    _, cit_tok = register_and_login(client, "reset_cit@example.com", "+919877777702")
    cit_hdr = {"Authorization": f"Bearer {cit_tok['access_token']}"}

    # Forgot & Reset password flow
    fp = client.post("/api/v1/auth/forgot-password", json={"email": "reset_cit@example.com"})
    assert fp.status_code == 200
    reset_token = fp.json()["demo_reset_token"]

    rp = client.post(
        "/api/v1/auth/reset-password",
        json={"token": reset_token, "new_password": "NewPassword@999"},
    )
    assert rp.status_code == 200

    # New password works
    new_login = client.post(
        "/api/v1/auth/login",
        json={"email": "reset_cit@example.com", "password": "NewPassword@999"},
    )
    assert new_login.status_code == 200

    # Contacts alias (/api/v1/contacts)
    c_add = client.post(
        "/api/v1/contacts",
        json={"name": "Brother", "phone": "+919877777799", "relationship_label": "Sibling", "priority": 1},
        headers=cit_hdr,
    )
    assert c_add.status_code == 201
    assert len(client.get("/api/v1/contacts", headers=cit_hdr).json()) == 1

    # Active incidents + cancel alias
    sos = client.post(
        "/api/v1/incidents/sos",
        json={"idempotency_key": "alias-sos-0001", "category": "other", "latitude": 28.61, "longitude": 77.21},
        headers=cit_hdr,
    )
    inc_id = sos.json()["incident"]["id"]
    assert len(client.get("/api/v1/incidents/active", headers=cit_hdr).json()) == 1
    assert client.post(f"/api/v1/incidents/{inc_id}/cancel", headers=cit_hdr).status_code == 200
    assert len(client.get("/api/v1/incidents/active", headers=cit_hdr).json()) == 0

    # ML & Analytics aliases
    assert client.get("/api/v1/ml/model-info", headers=cit_hdr).status_code == 200
    assert client.get("/api/v1/analytics/summary", headers=admin_hdr).status_code == 200
    assert client.get("/api/v1/analytics/response-times", headers=admin_hdr).status_code == 200
    assert client.get("/api/v1/admin/incidents", headers=admin_hdr).status_code == 200
