from typing import Optional
from pydantic import BaseModel, Field

from app.models.enums import UserRole
from app.schemas.types import AppEmailStr


class RegisterRequest(BaseModel):
    email: AppEmailStr
    phone: str = Field(min_length=7, max_length=20, pattern=r"^\+?[0-9\-\s]{7,20}$")
    full_name: str = Field(min_length=2, max_length=120)
    password: str = Field(min_length=8, max_length=128)
    role: UserRole = UserRole.USER
    location_consent_granted: bool = False
    # Optional responder registration fields when role == RESPONDER
    responder_type: Optional[str] = Field(default=None, max_length=40)
    badge_or_license_no: Optional[str] = Field(default=None, max_length=80)
    organization: Optional[str] = Field(default=None, max_length=150)


class LoginRequest(BaseModel):
    email: AppEmailStr
    password: str = Field(min_length=1, max_length=128)


class RefreshTokenRequest(BaseModel):
    refresh_token: str = Field(min_length=10)


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in_seconds: int
    role: UserRole
    user_id: str


class ForgotPasswordRequest(BaseModel):
    email: AppEmailStr


class ResetPasswordRequest(BaseModel):
    token: str = Field(min_length=10)
    new_password: str = Field(min_length=8, max_length=128)
