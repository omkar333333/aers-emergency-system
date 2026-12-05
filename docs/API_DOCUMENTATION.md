# REST & WebSocket API Documentation

Base URL: `/api/v1` (Interactive OpenAPI/Swagger UI served at `/docs`).

## Health
- `GET /health` — Service status, demo mode flag, India `112` fallback metadata.

## Authentication (`/api/v1/auth`)
- `POST /auth/register` — Register `USER` or `RESPONDER` (`ADMIN` blocked with HTTP 403).
- `POST /auth/login` — Issue JWT access + refresh tokens.
- `POST /auth/refresh` — Rotate access/refresh tokens.
- `POST /auth/forgot-password` — Request a time-limited password reset token (`demo_reset_token` returned in Demo Mode).
- `POST /auth/reset-password` — Reset password using a valid reset token.
- `GET /auth/me` — Current authenticated user profile.

## Users, Profile Images & Emergency Contacts (`/api/v1/users`, `/api/v1/contacts`)
- `GET /users/me` — Get profile (includes `profile_image_url`).
- `PATCH /users/me` — Update profile, blood group, medical notes, and location consent.
- `POST /users/me/profile-image` — Upload JPEG/PNG/WebP profile image (`multipart/form-data`, validated & resized to 512px JPEG; old photo preserved if upload fails).
- `DELETE /users/me/profile-image` — Remove profile image.
- `GET /users/profile-image/{filename}` — Serve stored profile image.
- `GET /users/me/contacts`, `POST /users/me/contacts`, `DELETE /users/me/contacts/{contact_id}` (and aliases `GET /contacts`, `POST /contacts`, `DELETE /contacts/{contact_id}`).
- `POST /users/me/device-tokens` — Register/refresh Android/Web FCM device token.

## Incidents & SOS (`/api/v1/incidents`)
- `POST /incidents/sos` — Trigger SOS with `idempotency_key`, GPS coordinates, accuracy, capture timestamp, advisory ML inference, and auto-dispatch.
- `GET /incidents` — Role-scoped incident list.
- `GET /incidents/{incident_id}` — Incident details (RBAC-enforced).
- `GET /incidents/{incident_id}/events` — Chronological incident event log.
- `PATCH /incidents/{incident_id}/status` — Update incident progress (`en_route`, `arrived`, `in_progress`, `resolved`, `cancelled`).

## Responders & Tracking (`/api/v1/responders`)
- `GET /responders/nearby` — Spatial query (`latitude`, `longitude`, `radius_meters`).
- `GET /responders/me` — Current responder profile.
- `PATCH /responders/me/availability` — Toggle availability (`available`/`offline`, requires `verified`).
- `POST /responders/me/location` — Stream live GPS breadcrumb with retention expiry.
- `GET /responders/incident/{incident_id}/track` — Recent GPS coordinates for an incident.

## Dispatch (`/api/v1/dispatch`)
- `GET /dispatch/me` — Responder's dispatch offers & active assignments.
- `POST /dispatch/{dispatch_id}/accept` — Accept dispatch offer.
- `POST /dispatch/{dispatch_id}/reject` — Reject with reason and auto-offer next nearest responder.
- `POST /dispatch/manual` — Admin-only manual dispatch trigger.

## Machine Learning & Analytics (`/api/v1/ml`, `/api/v1/analytics`)
- `POST /ml/classify` — Advisory emergency category, severity, and ETA inference.
- `GET /ml/hotspots?algorithm=dbscan|kmeans` — Geographic hotspot clusters.
- `GET /ml/report` — Admin-only test-split evaluation metrics & confusion matrices.
- `POST /ml/retrain` — Admin-only model retraining.
- `GET /analytics/overview` — Admin-only KPIs, response times, breakdowns, and heatmap points.

## Admin & Notifications (`/api/v1/admin`, `/api/v1/notifications`)
- `GET /admin/users`, `PATCH /admin/users/{user_id}` — Manage user accounts.
- `GET /admin/responders`, `PATCH /admin/responders/{responder_id}/verify` — Verify/suspend responders.
- `GET /admin/audit-logs` — Security & operational audit log viewer.
- `GET /notifications`, `PATCH /notifications/{id}/read` — User notification inbox.

## WebSockets (`/api/v1/ws`)
- `WS /api/v1/ws/incidents/{incident_id}?token=<JWT>` — Real-time incident status & responder GPS updates.
- `WS /api/v1/ws/responder?token=<JWT>` — Responder live dispatch offer feed.
- `WS /api/v1/ws/admin/monitoring?token=<JWT>` — Admin command center stream.
