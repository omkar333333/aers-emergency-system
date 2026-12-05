# Database Schema & PostGIS Spatial Design

## 1. Entity Relationship Diagram

```mermaid
erDiagram
    users ||--o{ emergency_contacts : has
    users ||--o| responders : profile
    users ||--o{ incidents : reports
    users ||--o{ notifications : receives
    users ||--o{ device_tokens : registers
    incidents ||--o{ incident_events : logs
    incidents ||--o{ dispatches : spawns
    incidents ||--o{ ml_predictions : receives
    responders ||--o{ dispatches : accepts
    responders ||--o{ responder_locations : streams

    users {
        string id PK
        string email UK
        string phone UK
        string role
        boolean location_consent_granted
    }
    responders {
        string id PK
        string user_id FK
        string verification_status
        string availability_status
        geography current_location_geog "POINT SRID 4326 (GiST)"
    }
    incidents {
        string id PK
        string reporter_id FK
        string idempotency_key UK
        string category
        string status
        string severity
        geography location_geog "POINT SRID 4326 (GiST)"
        boolean is_low_accuracy
        boolean is_location_stale
    }
```

## 2. Core Tables (11 Tables)
Implemented in [models.py](../backend/app/models/models.py) and migrated via [20261204_0001_initial_schema.py](../backend/alembic/versions/20261204_0001_initial_schema.py):
1. `users` — Citizen, responder, and admin accounts, Argon2id hashes, consent timestamps.
2. `emergency_contacts` — Priority-ordered personal SOS contacts.
3. `responders` — Responder credentials, admin verification state, availability, and current `GEOGRAPHY(POINT, 4326)` with GiST spatial index (`ix_responders_location_geog`).
4. `incidents` — SOS records with unique `idempotency_key`, GPS quality flags, and `GEOGRAPHY(POINT, 4326)` with GiST spatial index (`ix_incidents_location_geog`).
5. `incident_events` — Immutable lifecycle timeline (`sos_created`, `dispatch_offered`, `dispatch_accepted`, `dispatch_rejected`, `status_updated`).
6. `dispatches` — Responder offers, acceptance/rejection reasons, distance, ETA, and attempt tracking.
7. `responder_locations` — Live breadcrumb stream with `GEOGRAPHY(POINT, 4326)` + GiST index (`ix_responder_locations_geog`) and 30-day `expires_at` retention timestamp.
8. `ml_predictions` — Advisory category/severity/ETA outputs (`is_advisory_only = true`).
9. `notifications` — Multi-channel (`fcm`, `websocket`, `in_app`, `demo_simulated`) notification log with error tracking.
10. `device_tokens` — Registered Android/Web FCM tokens.
11. `audit_logs` — Security and operational audit trail with 365-day `expires_at`.
