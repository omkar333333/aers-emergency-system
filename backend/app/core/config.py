from functools import lru_cache
from pathlib import Path
from typing import List

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings loaded from environment variables or .env."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    APP_NAME: str = "AI-Powered Real-Time Emergency Response System"
    APP_ENV: str = "development"
    DEBUG: bool = True
    DEMO_MODE: bool = True
    API_V1_PREFIX: str = "/api/v1"

    # Security & JWT
    JWT_SECRET_KEY: str = "dev-only-change-this-to-a-64-char-cryptographic-secret-key"
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 30
    REFRESH_TOKEN_EXPIRE_DAYS: int = 7

    # CORS & HTTPS
    CORS_ORIGINS: List[str] = Field(
        default_factory=lambda: [
            "http://localhost:5173",
            "http://localhost:3000",
            "http://127.0.0.1:5173",
        ]
    )
    TRUSTED_HOSTS: List[str] = Field(default_factory=lambda: ["*"])
    FORCE_HTTPS: bool = False

    # Database
    DATABASE_URL: str = "sqlite:///./ers_dev.db"

    # Rate Limiting & Data Retention
    RATE_LIMIT_REQUESTS_PER_MINUTE: int = 120
    SOS_RATE_LIMIT_PER_MINUTE: int = 10
    LOCATION_RETENTION_DAYS: int = 30
    AUDIT_LOG_RETENTION_DAYS: int = 365

    # GPS & Dispatch Constraints
    MAX_ACCEPTABLE_GPS_ACCURACY_METERS: float = 150.0
    STALE_LOCATION_THRESHOLD_SECONDS: int = 120
    DEFAULT_SEARCH_RADIUS_METERS: float = 15000.0
    MAX_DISPATCH_ATTEMPTS: int = 5

    # Firebase Cloud Messaging
    FCM_ENABLED: bool = False
    FCM_PROJECT_ID: str = ""
    GOOGLE_APPLICATION_CREDENTIALS: str = ""

    # Zero-API-Key Mapping Endpoints
    OSM_TILE_URL: str = "https://tile.openstreetmap.org/{z}/{x}/{y}.png"
    OVERPASS_API_URL: str = "https://overpass-api.de/api/interpreter"
    OSRM_BASE_URL: str = "https://router.project-osrm.org"

    # ML Artifacts & Media Storage
    ML_ARTIFACTS_DIR: str = str(Path(__file__).resolve().parent.parent / "ml" / "artifacts")
    PROFILE_MEDIA_DIR: str = str(Path(__file__).resolve().parent.parent.parent / "media" / "profiles")
    MAX_PROFILE_IMAGE_BYTES: int = 5 * 1024 * 1024


@lru_cache
def get_settings() -> Settings:
    return Settings()
