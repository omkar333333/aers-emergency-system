# Software Requirements Specification (SRS)

## 1. Purpose & Scope
This Software Requirements Specification defines the functional, non-functional, security, machine learning, and reliability requirements for the **AI-Powered Real-Time Emergency Response System Using Geolocation, Data Analytics and Machine Learning**.

> **Safety Boundary:** This system is strictly an academic prototype with a Demo Mode for simulated responders and notifications. It is not a certified 112 PSAP dispatch network and provides an explicit manual `112` dialing fallback across user interfaces.

## 2. User Roles & RBAC Matrix
| Role | Capabilities | Server-Side Restrictions |
| --- | --- | --- |
| `USER` | Register/login, manage profile & location consent, manage up to 10 emergency contacts, trigger SOS, cancel own active SOS, view own history & live tracking | Cannot verify responders, cannot view other citizens' incidents, cannot access admin analytics |
| `RESPONDER` | Register with badge/license & org, toggle availability (only after `verified`), stream GPS, accept/reject offered dispatches, update assigned incident status | Cannot go online before admin verification; cannot access other responders' dispatches or admin management |
| `ADMIN` | Monitor all incidents, view live spatial maps & heatmaps, verify/suspend responders, manage users, manual dispatch, view analytics, audit logs, and ML evaluation reports | Cannot be self-assigned via `/auth/register` |

## 3. Functional Requirements
1. **Authentication & Security:** Argon2id password hashing, JWT access (30m) and refresh (7d) tokens, sliding-window rate limiting, and security audit logging.
2. **SOS & Geolocation:** Six emergency categories (`medical`, `accident`, `fire`, `personal_safety`, `natural_disaster`, `other`), GPS capture with accuracy and staleness tagging, idempotency deduplication, and 30-second duplicate SOS guard.
3. **Dispatch & Tracking:** PostGIS `ST_DWithin` / `ST_Distance` nearest-responder query, category-preferred responder matching, automatic re-dispatch on rejection, `no_responder` fallback alerting, and live WebSocket + REST location tracking.
4. **Advisory ML & Analytics:**
   - TF-IDF + Logistic Regression emergency category baseline
   - XGBoost vs Random Forest severity classification
   - Random Forest response-time regression
   - DBSCAN & K-Means geographic hotspot clustering
   - Strictly advisory: ML exceptions or latency never delay or block SOS creation.
5. **Resilience & Error Handling:** Handles disabled GPS, denied permissions, low accuracy (>150m), stale fixes (>120s), offline SOS queuing with local persistence and exponential backoff, WebSocket disconnect auto-reconnect, backend downtime, expired sessions, rate limiting, and FCM failures.

## 4. Non-Functional Requirements
- **Data Minimization & Retention:** Responder location breadcrumbs carry a configurable 30-day `expires_at`; audit logs carry a 365-day `expires_at`.
- **Consent:** Explicit location sharing consent tracked with timestamp (`location_consent_updated_at`).
- **Transport Security:** CORS restricted by config, security headers (`X-Content-Type-Options`, `X-Frame-Options`, optional HSTS) enforced via middleware, TLS termination ready behind reverse proxy.
