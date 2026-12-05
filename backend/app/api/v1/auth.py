from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.deps import get_current_user
from app.core.rate_limit import client_identifier, rate_limiter
from app.core.security import (
    PyJWTError,
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_password,
    verify_password,
)
from app.db.session import get_db
from app.models.enums import ResponderStatus, UserRole, VerificationStatus
from app.models.models import Responder, User
from app.schemas.auth import (
    ForgotPasswordRequest,
    LoginRequest,
    RefreshTokenRequest,
    RegisterRequest,
    ResetPasswordRequest,
    TokenResponse,
)
from app.schemas.user import UserOut
from app.services.audit import record_audit_log

router = APIRouter(prefix="/auth", tags=["Authentication"])


@router.post("/register", response_model=UserOut, status_code=status.HTTP_201_CREATED)
def register(payload: RegisterRequest, request: Request, db: Session = Depends(get_db)):
    settings = get_settings()
    rate_limiter.check(client_identifier(request), settings.RATE_LIMIT_REQUESTS_PER_MINUTE)

    # Public registration cannot self-assign ADMIN role (strict RBAC protection)
    if payload.role == UserRole.ADMIN:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin accounts cannot be created via public registration.",
        )

    existing = (
        db.query(User)
        .filter((User.email == payload.email.lower()) | (User.phone == payload.phone))
        .first()
    )
    if existing:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An account with this email or phone number already exists.",
        )

    now = datetime.now(timezone.utc)
    user = User(
        email=payload.email.lower(),
        phone=payload.phone.strip(),
        full_name=payload.full_name.strip(),
        password_hash=hash_password(payload.password),
        role=payload.role,
        location_consent_granted=payload.location_consent_granted,
        location_consent_updated_at=now if payload.location_consent_granted else None,
    )
    db.add(user)
    db.flush()

    if payload.role == UserRole.RESPONDER:
        if not payload.badge_or_license_no or not payload.organization:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Responder registration requires badge_or_license_no and organization.",
            )
        responder = Responder(
            user_id=user.id,
            responder_type=(payload.responder_type or "ambulance").lower(),
            badge_or_license_no=payload.badge_or_license_no.strip(),
            organization=payload.organization.strip(),
            verification_status=VerificationStatus.PENDING,
            availability_status=ResponderStatus.OFFLINE,
            is_simulated=False,
        )
        db.add(responder)

    record_audit_log(
        db,
        action="user_registered",
        resource_type="user",
        resource_id=user.id,
        actor_id=user.id,
        actor_role=user.role.value,
        ip_address=request.client.host if request.client else None,
        metadata={"role": user.role.value},
    )
    db.commit()
    db.refresh(user)
    return user


@router.post("/login", response_model=TokenResponse)
def login(payload: LoginRequest, request: Request, db: Session = Depends(get_db)):
    settings = get_settings()
    rate_limiter.check(client_identifier(request), settings.RATE_LIMIT_REQUESTS_PER_MINUTE)

    user = db.query(User).filter(User.email == payload.email.lower()).first()
    if user is None or not verify_password(payload.password, user.password_hash):
        record_audit_log(
            db,
            action="login_failed",
            resource_type="auth",
            ip_address=request.client.host if request.client else None,
            metadata={"email": payload.email.lower()},
        )
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password",
        )

    if not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Account is deactivated",
        )

    access_token = create_access_token(subject=user.id, role=user.role.value)
    refresh_token = create_refresh_token(subject=user.id, role=user.role.value)

    record_audit_log(
        db,
        action="login_succeeded",
        resource_type="auth",
        resource_id=user.id,
        actor_id=user.id,
        actor_role=user.role.value,
        ip_address=request.client.host if request.client else None,
    )
    db.commit()
    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        expires_in_seconds=settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        role=user.role,
        user_id=user.id,
    )


@router.post("/refresh", response_model=TokenResponse)
def refresh_token(payload: RefreshTokenRequest, db: Session = Depends(get_db)):
    settings = get_settings()
    try:
        claims = decode_token(payload.refresh_token)
    except PyJWTError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token expired or invalid",
        )
    if claims.get("type") != "refresh":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid refresh token")

    user = db.get(User, claims.get("sub"))
    if user is None or not user.is_active:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Account unavailable")

    return TokenResponse(
        access_token=create_access_token(subject=user.id, role=user.role.value),
        refresh_token=create_refresh_token(subject=user.id, role=user.role.value),
        expires_in_seconds=settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        role=user.role,
        user_id=user.id,
    )


@router.get("/me", response_model=UserOut)
def get_me(current_user: User = Depends(get_current_user)):
    return current_user


@router.post("/forgot-password")
def forgot_password(payload: ForgotPasswordRequest, request: Request, db: Session = Depends(get_db)):
    from datetime import timedelta

    settings = get_settings()
    user = db.query(User).filter(User.email == payload.email.lower()).first()
    reset_token: str | None = None
    if user and user.is_active:
        reset_token = create_access_token(
            subject=user.id,
            role=user.role.value,
            extra_claims={"purpose": "password_reset"},
            expires_delta=timedelta(minutes=15),
        )
        record_audit_log(
            db,
            action="password_reset_requested",
            resource_type="auth",
            resource_id=user.id,
            actor_id=user.id,
            actor_role=user.role.value,
            ip_address=request.client.host if request.client else None,
        )
        db.commit()

    resp: dict[str, object] = {
        "message": "If an active account exists for this email, password reset instructions have been issued.",
    }
    if settings.DEMO_MODE and reset_token is not None:
        resp["demo_reset_token"] = reset_token
    return resp


@router.post("/reset-password")
def reset_password(payload: ResetPasswordRequest, request: Request, db: Session = Depends(get_db)):
    try:
        claims = decode_token(payload.token)
    except PyJWTError:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Password reset token is invalid or expired.",
        )
    if claims.get("purpose") != "password_reset":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid reset token scope.")
    user = db.get(User, claims.get("sub"))
    if user is None or not user.is_active:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Account unavailable.")

    user.password_hash = hash_password(payload.new_password)
    record_audit_log(
        db,
        action="password_reset_completed",
        resource_type="auth",
        resource_id=user.id,
        actor_id=user.id,
        actor_role=user.role.value,
        ip_address=request.client.host if request.client else None,
    )
    db.commit()
    return {"message": "Password updated successfully. Please sign in with your new password."}
