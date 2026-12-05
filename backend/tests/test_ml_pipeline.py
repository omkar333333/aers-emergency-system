from tests.test_auth_rbac import register_and_login
from tests.test_dispatch_tracking import _create_admin_token


def test_ml_classification_hotspots_and_report(client, db_session):
    admin_token = _create_admin_token(client, db_session)
    admin_hdr = {"Authorization": f"Bearer {admin_token}"}
    _, cit_tok = register_and_login(client, "ml_cit@example.com", "+919833333301", "USER")
    cit_hdr = {"Authorization": f"Bearer {cit_tok['access_token']}"}

    classify_res = client.post(
        "/api/v1/ml/classify",
        json={
            "description": "Third floor apartment kitchen LPG cylinder fire with thick smoke",
            "hour_of_day": 23,
            "people_affected": 4,
            "has_injury": True,
            "is_night": True,
        },
        headers=cit_hdr,
    )
    assert classify_res.status_code == 200
    body = classify_res.json()
    assert body["predicted_category"] == "fire"
    assert body["is_advisory_only"] is True
    assert "advisory" in body["advisory_disclaimer"].lower()

    # Hotspot detection (DBSCAN and K-Means)
    dbscan_res = client.get("/api/v1/ml/hotspots?algorithm=dbscan", headers=admin_hdr)
    assert dbscan_res.status_code == 200
    assert dbscan_res.json()["algorithm"] == "dbscan"
    assert len(dbscan_res.json()["hotspots"]) >= 3

    km_res = client.get("/api/v1/ml/hotspots?algorithm=kmeans&n_clusters=5", headers=admin_hdr)
    assert km_res.status_code == 200
    assert len(km_res.json()["hotspots"]) == 5

    # Full evaluation report
    rep_res = client.get("/api/v1/ml/report", headers=admin_hdr)
    assert rep_res.status_code == 200
    rep = rep_res.json()
    assert "SYNTHETIC" in rep["dataset_notice"]
    assert rep["train_size"] + rep["test_size"] == rep["dataset_size"]
    assert 0.5 < rep["category_model"]["macro_f1"] <= 1.0
    assert len(rep["category_model"]["confusion_matrix"]) == 6
    assert len(rep["severity_model"]["confusion_matrix"]) == 4
