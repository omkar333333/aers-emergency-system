# System Architecture

## 1. High-Level Component Architecture

```mermaid
flowchart TB
    subgraph Clients["Client Applications"]
        Flutter["Flutter Android App\n(Citizen & Responder)"]
        AdminUI["React + TS + Tailwind\nAdmin Dashboard"]
    end

    subgraph Edge["Security & Transport"]
        API["FastAPI REST API (/api/v1)\nJWT + RBAC + Rate Limiter"]
        WS["WebSocket Rooms\n(/ws/incidents, /ws/responder, /ws/admin)"]
    end

    subgraph Core["Backend Services & ML"]
        Dispatch["Dispatch & Fallback Engine"]
        Geo["PostGIS Geo Service\n(ST_DWithin / ST_Distance)"]
        ML["Advisory ML Engine\n(TF-IDF, XGBoost, DBSCAN, K-Means)"]
        Notif["Notification Dispatcher\n(FCM + Demo/In-App)"]
    end

    subgraph Data["Persistence"]
        PG["PostgreSQL 16 + PostGIS 3.4\n(11 Tables + GiST Spatial Indexes)"]
    end

    Flutter -->|HTTPS / JSON + Idempotency Keys| API
    Flutter <-->|WSS Live Updates| WS
    AdminUI -->|HTTPS / JSON| API
    AdminUI <-->|WSS Monitoring| WS

    API --> Dispatch
    API --> Geo
    API --> ML
    API --> Notif
    Dispatch --> Geo
    Dispatch --> Notif
    API --> PG
    Geo --> PG
    Dispatch --> WS
```

## 2. Offline-Resilient SOS & Fallback Dispatch Flow

```mermaid
sequenceDiagram
    actor Citizen
    participant App as Flutter App + Offline Queue
    participant API as FastAPI SOS Endpoint
    participant ML as Advisory ML (Non-Blocking)
    participant PG as PostgreSQL + PostGIS
    participant R1 as Nearest Responder
    participant R2 as Fallback Responder

    Citizen->>App: Tap SOS + Category
    App->>App: Capture GPS (handle disabled/denied/stale/low-acc)
    App->>App: Persist locally (status=submitting, uuid idempotency_key)
    alt Network Offline / Backend Down
        App-->>Citizen: Show QUEUED OFFLINE + Offer Call 112
        App->>App: Exponential backoff retry (2s..64s)
    end
    App->>API: POST /api/v1/incidents/sos (idempotency_key)
    API->>PG: Check idempotency_key & 30s duplicate SOS guard
    API->>ML: Predict advisory category, severity & ETA
    API->>PG: ST_DWithin query for nearest verified available responder
    API->>PG: Create Incident + Dispatch Offer + AuditLog
    API-->>App: 201 Created (delivery_state="delivered")
    App-->>Citizen: Show CONFIRMED DELIVERED + Live Tracking
    API-->>R1: Push Notification + WS dispatch_offered
    R1->>API: POST /api/v1/dispatch/{id}/reject
    API->>PG: Auto re-dispatch to next nearest responder
    API-->>R2: Push Notification + WS dispatch_offered
    R2->>API: POST /api/v1/dispatch/{id}/accept
    R2->>API: Stream GPS + Update status (en_route -> arrived -> resolved)
```
