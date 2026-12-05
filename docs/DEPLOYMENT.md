# Deployment & Setup Instructions

## 1. Environment Configuration
1. Copy `.env.example` to `.env`.
2. Generate a strong `JWT_SECRET_KEY`:
   ```bash
   python -c "import secrets; print(secrets.token_hex(32))"
   ```
3. Set `POSTGRES_PASSWORD` and `DATABASE_URL` for PostgreSQL + PostGIS.
4. For production HTTPS deployment behind Nginx/Caddy/ALB:
   - Set `APP_ENV=production`, `DEBUG=false`, `DEMO_MODE=false`, `FORCE_HTTPS=true`.
   - Restrict `CORS_ORIGINS` and `TRUSTED_HOSTS` to your production domain.
5. Optional External Keys & Configurable Mapping Endpoints:
   - **Firebase Cloud Messaging**: Set `FCM_ENABLED=true`, `FCM_PROJECT_ID`, and mount service account JSON at `GOOGLE_APPLICATION_CREDENTIALS`.
   - **Zero-API-Key Mapping Endpoints**: Defaults to OpenStreetMap tiles, public Overpass API, and public OSRM demo server. Override via `--dart-define=OSM_TILE_URL=...`, `--dart-define=OVERPASS_API_URL=...`, `--dart-define=OSRM_BASE_URL=...` if hosting private instances.

## 2. Docker Compose Deployment (Recommended)
```bash
docker compose up --build -d
```
This runs:
- `postgis/postgis:16-3.4-alpine` (with healthcheck)
- Backend migrations (`alembic upgrade head`), ML training (`python -m app.ml.train`), Demo seed (`python -m scripts.seed_demo`), and `uvicorn app.main:app`
- React Admin Dashboard served via Nginx on port `5173`.

## 3. Manual Local Verification
### Backend
```bash
cd backend
pip install -r requirements.txt
alembic upgrade head
python -m app.ml.train
python -m scripts.seed_demo
pytest -v
uvicorn app.main:app --reload --port 8000
```

### Admin Dashboard
```bash
cd admin_dashboard
npm install
npm run build
npm run dev
```

### Flutter Android App
```bash
cd mobile_flutter
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1 --dart-define=DEMO_MODE=true
```
