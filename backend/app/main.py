from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse

from app.api.v1.router import api_router
from app.core.config import get_settings
from app.core.logging_config import setup_logging
from app.db.base import Base
from app.db.session import engine
from app.ml.inference import advisory_ml_service


@asynccontextmanager
async def lifespan(app: FastAPI):
    settings = get_settings()
    setup_logging(settings.DEBUG)
    if settings.DATABASE_URL.startswith("sqlite"):
        Base.metadata.create_all(bind=engine)
        from sqlalchemy import inspect, text

        insp = inspect(engine)
        cols = {c["name"] for c in insp.get_columns("users")}
        if "profile_image_url" not in cols:
            with engine.begin() as conn:
                conn.execute(text("ALTER TABLE users ADD COLUMN profile_image_url VARCHAR(512)"))
    advisory_ml_service.ensure_loaded()
    yield


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(
        title=settings.APP_NAME,
        version="1.0.0",
        description=(
            "Academic Production-Style Emergency Response Platform using PostGIS Geolocation, "
            "WebSockets, FCM, and Advisory Machine Learning. "
            "DISCLAIMER: Not an official emergency dispatch service. In India, dial 112 for real emergencies."
        ),
        lifespan=lifespan,
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.CORS_ORIGINS,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @app.middleware("http")
    async def add_security_headers(request: Request, call_next):
        response = await call_next(request)
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
        if settings.FORCE_HTTPS:
            response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
        return response

    @app.get("/health", tags=["Health"])
    def healthcheck():
        return JSONResponse(
            {
                "status": "ok",
                "app": settings.APP_NAME,
                "environment": settings.APP_ENV,
                "demo_mode": settings.DEMO_MODE,
                "india_emergency_fallback": "112",
                "academic_notice": (
                    "Academic demonstration system only; not connected to official 112 dispatch."
                ),
            }
        )

    @app.get("/download/apk", tags=["Downloads"])
    def download_android_apk():
        apk_path = (
            Path(__file__).resolve().parent.parent.parent
            / "mobile_flutter"
            / "build"
            / "app"
            / "outputs"
            / "flutter-apk"
            / "app-release.apk"
        )
        if not apk_path.exists():
            raise HTTPException(status_code=404, detail="APK not built yet")
        return FileResponse(
            path=str(apk_path),
            media_type="application/vnd.android.package-archive",
            filename="aers-emergency-v1.1.3.apk",
            headers={
                "Cache-Control": "no-store, no-cache, must-revalidate",
                "Pragma": "no-cache",
            },
        )

    app.include_router(api_router, prefix=settings.API_V1_PREFIX)
    return app


app = create_app()
