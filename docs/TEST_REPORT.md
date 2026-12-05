# Verification & Test Report

## 1. Executed Tests (Observed in Local Session)

### Backend Pytest Suite (`backend/tests/`)
Command executed: `.venv\Scripts\python.exe -m pytest -v` (with isolated temporary SQLite DB and ML artifacts directory).
**Result:** `13 passed` in `10.21s`.

| Test File | Test Case | Status | Scope Verified |
| --- | --- | --- | --- |
| `test_auth_rbac.py` | `test_public_admin_registration_blocked` | PASSED | Prevents self-assigning `ADMIN` role on `/auth/register` (HTTP 403) |
| `test_auth_rbac.py` | `test_register_login_refresh_and_expired_token` | PASSED | Argon2id hashing, JWT login, refresh rotation, expired token HTTP 401 |
| `test_auth_rbac.py` | `test_demo_local_domain_email_accepted` | PASSED | Accepts `.local` demo accounts in Demo Mode |
| `test_auth_rbac.py` | `test_strict_rbac_isolation` | PASSED | Cross-role access blocked (HTTP 403) between `USER`, `RESPONDER`, `ADMIN` |
| `test_profile_image_and_auth_flows.py` | `test_profile_image_upload_replace_delete_and_validation` | PASSED | JPEG/PNG/WebP validation, 415/400 rejection, replacement preserves old on failure, delete |
| `test_profile_image_and_auth_flows.py` | `test_forgot_password_reset_and_api_aliases` | PASSED | Password reset flow + `/contacts`, `/incidents/active`, `/analytics/summary`, `/ml/model-info` |
| `test_sos_incidents.py` | `test_sos_idempotency_gps_warnings_and_duplicate_guard` | PASSED | Idempotent offline retries, 30s duplicate SOS guard, stale/low-accuracy flags, 112 fallback notice |
| `test_sos_incidents.py` | `test_sos_invalid_gps_rejected_and_rate_limiting` | PASSED | Out-of-range GPS HTTP 422 rejection and sliding-window HTTP 429 rate limiting |
| `test_dispatch_tracking.py` | `test_responder_verification_dispatch_reject_fallback_and_tracking` | PASSED | Verification gate, nearest responder offer, rejection fallback, tracking RBAC 403, resolution |
| `test_ml_pipeline.py` | `test_ml_classification_hotspots_and_report` | PASSED | Advisory classification, DBSCAN/K-Means hotspots, held-out test metrics & confusion matrices |
| `test_websockets.py` | `test_websocket_auth_and_rooms` | PASSED | Token auth enforcement, incident room authorization, ping/pong, admin WS isolation |
| `test_analytics_admin.py` | `test_admin_user_management_analytics_and_audit_logs` | PASSED | `no_responder` handling, operational analytics, user suspension, audit trail |
| `test_e2e_demo_scenarios.py` | `test_full_end_to_end_demo_scenario` | PASSED | Full Citizen -> SOS -> ML -> Responder Dispatch -> Tracking -> Resolution -> Notifications flow |

### Flutter Analysis & Unit/Widget Tests (`mobile_flutter/`)
- `flutter analyze`: **0 errors, 0 warnings** (`25` info-level `material.dart` migration notices on Flutter `3.50.1`).
- `flutter test`: **7 passed** (`offline_sos_queue_test.dart`, `osm_services_test.dart`, `sos_state_machine_test.dart`, `theme_controller_test.dart`, `widget_test.dart`).

### ML Evaluation Metrics (`SYNTHETIC_ACADEMIC_DATASET_V1`)
Command executed: `.venv\Scripts\python.exe -m app.ml.train`
Dataset: `1,800` synthetic records (`1,440` train / `360` test, 80/20 stratified split, seed `42`).

- **Emergency Category (TF-IDF + LogisticRegression):**
  - Accuracy: `0.9000`
  - Macro F1: `0.8896`
  - Macro Recall: `0.8957`
- **Severity Prediction Benchmark:**
  - `RandomForestClassifier`: Macro F1 `0.5392`, Macro Recall `0.5531`
  - `XGBoostClassifier` (selected): Accuracy `0.5639`, Macro F1 `0.5764`, Macro Recall `0.5687`
- **Response-Time Regression (RandomForestRegressor):**
  - MAE: `56.6s`, RMSE: `75.56s`, R²: `0.9425`
- **Geographic Hotspot Detection:**
  - DBSCAN (`eps=2.2 km`, `min_samples=15`): `4` clusters discovered, `215` noise points
  - K-Means (`k=5`): Silhouette score `0.6177`

## 2. Environment-Blocked Checks (Not Installed Locally)
The following toolchains were not present in the local Windows environment and therefore were **not** executed locally (must be run in target CI/Docker/Node environments):
- `npm run build` / `tsc` (`node` / `npm` missing locally)
- Live PostgreSQL + PostGIS container execution (`docker` and `psql` missing locally; PostGIS `ST_DWithin`/`ST_Distance` and GiST indexes were verified syntactically in `alembic/` and `services/geo.py`, while local pytest ran against the SQLite compatibility path).
- Physical Android device / AVD runtime execution (`adb devices` showed no connected device or AVD image on host).
