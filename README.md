# AI-Powered Real-Time Emergency Response System Using Geolocation, Data Analytics and Machine Learning

> **ACADEMIC PROTOTYPE DISCLAIMER:** This software is an academic major project demonstration system. It is **NOT** connected to any official government or public emergency dispatch network (such as India's ERSS 112). In a real emergency in India, **dial 112 immediately**. All Machine Learning predictions are strictly **advisory** and never delay, block, or deny emergency SOS dispatch.

## Overview

A full-stack, production-style emergency response platform combining:
- **Flutter Android Client (`mobile_flutter/`)**: Zero-API-Key mapping with `flutter_map` + OpenStreetMap tiles, OpenStreetMap Overpass API nearby facility discovery (`hospital`, `clinic`, `police`, `fire_station`, `pharmacy`), public OSRM routing polyline + ETA, real Geolocator GPS (no fabricated coordinates), offline SOS queue with exponential backoff, idempotency keys, WebSockets, FCM fallback, manual `112` calling fallback, and Responder Duty console.
- **FastAPI Backend (`backend/`)**: Strict server-side RBAC (`USER`, `RESPONDER`, `ADMIN`), Argon2id password hashing, JWT access/refresh tokens, PostGIS `GEOGRAPHY(POINT, 4326)` spatial queries (`ST_DWithin`, `ST_Distance`), GiST spatial indexes, Alembic migrations, WebSockets, FCM integration, rate limiting, and audit logging.
- **Machine Learning & Analytics (`backend/app/ml/`)**: TF-IDF + Logistic Regression emergency classification, XGBoost vs Random Forest severity prediction, Random Forest response-time regression, and DBSCAN + K-Means geographic hotspot clustering evaluated on a documented synthetic academic dataset (`SYNTHETIC_ACADEMIC_DATASET_V1`).
- **React + TypeScript + Tailwind Admin Dashboard (`admin_dashboard/`)**: Real-time WebSocket incident monitoring, live spatial map & hotspot overlays, responder verification, user management, operational analytics, and ML evaluation reports.

## Repository Structure

```
├── .env.example
├── docker-compose.yml
├── backend/                  # FastAPI + SQLAlchemy + PostGIS + Alembic + ML + Pytest
├── mobile_flutter/           # Flutter Android app (14 screens + resilience tests)
├── admin_dashboard/          # React + TypeScript + Tailwind CSS admin UI
└── docs/                     # Architecture, SRS, API docs, DB schema, Deployment, Test Report
```

## Quick Start (Docker Compose)

1. Copy `.env.example` to `.env` and update secrets (`JWT_SECRET_KEY`, `POSTGRES_PASSWORD`).
2. Start PostgreSQL/PostGIS, FastAPI backend, and React Admin Dashboard:
   ```bash
   docker compose up --build
   ```
3. Access services:
   - Backend API & Swagger UI: `http://localhost:8000/docs`
   - Admin Dashboard: `http://localhost:5173`
   - Health Check: `http://localhost:8000/health`

## Demo Mode Credentials (`scripts/seed_demo.py`)

| Role | Email | Password | Notes |
| --- | --- | --- | --- |
| `ADMIN` | `admin@demo.ers.local` | `Admin@12345` | Full command dashboard access |
| `USER` | `citizen@demo.ers.local` | `Citizen@12345` | Demo citizen with emergency contact |
| `RESPONDER` | `ambulance@demo.ers.local` | `Responder@12345` | Verified simulated Ambulance Unit A1 |
| `RESPONDER` | `police@demo.ers.local` | `Responder@12345` | Verified simulated Patrol Unit P1 |
| `RESPONDER` | `fire@demo.ers.local` | `Responder@12345` | Verified simulated Fire Tender F1 |

## Zero-API-Key Mapping & Public Service Limitations

This project requires **zero paid mapping API keys** (no Google Maps, Mapbox, or MapTiler keys):
- **Map Tiles:** `https://tile.openstreetmap.org/{z}/{x}/{y}.png` (`flutter_map` with `© OpenStreetMap contributors` attribution and package `User-Agent`). Subject to OpenStreetMap tile usage policy and rate limits in heavy production traffic.
- **Nearby Facilities:** OpenStreetMap Overpass API (`https://overpass-api.de/api/interpreter`, configurable via `OVERPASS_API_URL`) with 5-minute grid caching, 4-second request cooldown, timeouts, and retries. **Limitation:** Community-mapped OSM coverage varies by region; missing facilities do not imply none exist.
- **Routing & ETA:** Public OSRM demo server (`https://router.project-osrm.org`, configurable via `OSRM_BASE_URL`). **Limitation:** Development/demonstration routing only—no guaranteed live traffic, road closures, or emergency vehicle signal priority.

## Documentation

- [Architecture & Diagrams](docs/ARCHITECTURE.md)
- [Software Requirements Specification (SRS)](docs/SRS.md)
- [REST & WebSocket API Documentation](docs/API_DOCUMENTATION.md)
- [Database & PostGIS Schema](docs/DATABASE_SCHEMA.md)
- [Deployment Guide](docs/DEPLOYMENT.md)
- [Verification & Test Report](docs/TEST_REPORT.md)
