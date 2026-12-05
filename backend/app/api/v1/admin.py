from datetime import datetime, timezone
from typing import List

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.core.deps import require_roles
from app.db.session import get_db
from app.models.enums import UserRole, VerificationStatus
from app.models.models import AuditLog, Incident, Responder, User
from app.schemas.admin import AdminUserStatusUpdate, AuditLogOut
from app.schemas.incident import IncidentOut
from app.schemas.responder import ResponderOut, ResponderVerifyRequest
from app.schemas.user import UserOut
from app.services.audit import record_audit_log

router = APIRouter(prefix="/admin", tags=["Admin Management"])


@router.get("/users", response_model=List[UserOut])
def list_users(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return db.query(User).order_by(User.created_at.desc()).limit(200).all()


@router.patch("/users/{user_id}", response_model=UserOut)
def update_user_status(
    user_id: str,
    payload: AdminUserStatusUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    user.is_active = payload.is_active
    if payload.role is not None:
        user.role = payload.role

    record_audit_log(
        db,
        action="admin_user_updated",
        resource_type="user",
        resource_id=user.id,
        actor_id=current_user.id,
        actor_role=current_user.role.value,
        metadata={"is_active": user.is_active, "role": user.role.value},
    )
    db.commit()
    db.refresh(user)
    return user


@router.get("/responders", response_model=List[ResponderOut])
def list_responders(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return db.query(Responder).order_by(Responder.created_at.desc()).limit(200).all()


@router.get("/incidents", response_model=List[IncidentOut])
def admin_list_incidents(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return db.query(Incident).order_by(Incident.created_at.desc()).limit(200).all()


@router.patch("/responders/{responder_id}/verify", response_model=ResponderOut)
@router.post("/responders/{responder_id}/verify", response_model=ResponderOut)
def verify_responder(
    responder_id: str,
    payload: ResponderVerifyRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    responder = db.get(Responder, responder_id)
    if responder is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Responder not found")

    responder.verification_status = payload.verification_status
    if payload.verification_status == VerificationStatus.VERIFIED:
        responder.verified_by = current_user.id
        responder.verified_at = datetime.now(timezone.utc)

    record_audit_log(
        db,
        action="responder_verification_updated",
        resource_type="responder",
        resource_id=responder.id,
        actor_id=current_user.id,
        actor_role=current_user.role.value,
        metadata={"verification_status": payload.verification_status.value},
    )
    db.commit()
    db.refresh(responder)
    return responder


@router.get("/audit-logs", response_model=List[AuditLogOut])
def list_audit_logs(
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles(UserRole.ADMIN)),
):
    return db.query(AuditLog).order_by(AuditLog.created_at.desc()).limit(200).all()
