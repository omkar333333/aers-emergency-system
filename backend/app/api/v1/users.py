from datetime import datetime, timezone
from typing import List

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from fastapi.responses import FileResponse
from sqlalchemy.orm import Session

from app.core.deps import get_current_user
from app.db.session import get_db
from app.models.models import DeviceToken, EmergencyContact, User
from app.schemas.user import (
    DeviceTokenRegisterRequest,
    EmergencyContactCreate,
    EmergencyContactOut,
    UserOut,
    UserUpdateRequest,
)
from app.services.audit import record_audit_log
from app.services.storage import profile_image_storage

router = APIRouter(prefix="/users", tags=["Users & Emergency Contacts"])
contacts_router = APIRouter(prefix="/contacts", tags=["Emergency Contacts"])


@router.get("/me", response_model=UserOut)
def get_profile(current_user: User = Depends(get_current_user)):
    return current_user


@router.patch("/me", response_model=UserOut)
def update_profile(
    payload: UserUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    if payload.full_name is not None:
        current_user.full_name = payload.full_name.strip()
    if payload.phone is not None:
        current_user.phone = payload.phone.strip()
    if payload.blood_group is not None:
        current_user.blood_group = payload.blood_group.strip()
    if payload.medical_notes is not None:
        current_user.medical_notes = payload.medical_notes.strip()
    if payload.location_consent_granted is not None:
        current_user.location_consent_granted = payload.location_consent_granted
        current_user.location_consent_updated_at = datetime.now(timezone.utc)

    record_audit_log(
        db,
        action="profile_updated",
        resource_type="user",
        resource_id=current_user.id,
        actor_id=current_user.id,
        actor_role=current_user.role.value,
        metadata={"location_consent_granted": current_user.location_consent_granted},
    )
    db.commit()
    db.refresh(current_user)
    return current_user


@router.post("/me/profile-image", response_model=UserOut)
async def upload_profile_image(
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    old_url = current_user.profile_image_url
    new_url = await profile_image_storage.save_profile_image(current_user.id, file)
    try:
        current_user.profile_image_url = new_url
        record_audit_log(
            db,
            action="profile_image_uploaded",
            resource_type="user",
            resource_id=current_user.id,
            actor_id=current_user.id,
            actor_role=current_user.role.value,
        )
        db.commit()
        db.refresh(current_user)
    except Exception:
        db.rollback()
        profile_image_storage.delete_by_url(new_url)
        raise
    if old_url and old_url != new_url:
        profile_image_storage.delete_by_url(old_url)
    return current_user


@router.delete("/me/profile-image", response_model=UserOut)
def delete_profile_image(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    old_url = current_user.profile_image_url
    current_user.profile_image_url = None
    record_audit_log(
        db,
        action="profile_image_deleted",
        resource_type="user",
        resource_id=current_user.id,
        actor_id=current_user.id,
        actor_role=current_user.role.value,
    )
    db.commit()
    db.refresh(current_user)
    profile_image_storage.delete_by_url(old_url)
    return current_user


@router.get("/profile-image/{filename}")
def get_profile_image(filename: str):
    path = profile_image_storage.resolve_safe_path(filename)
    return FileResponse(path=str(path), media_type="image/jpeg")


def _list_contacts_impl(db: Session, user_id: str) -> List[EmergencyContact]:
    return (
        db.query(EmergencyContact)
        .filter(EmergencyContact.user_id == user_id)
        .order_by(EmergencyContact.priority.asc())
        .all()
    )


def _add_contact_impl(
    payload: EmergencyContactCreate, db: Session, user_id: str
) -> EmergencyContact:
    count = db.query(EmergencyContact).filter(EmergencyContact.user_id == user_id).count()
    if count >= 10:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Maximum of 10 emergency contacts allowed per user.",
        )

    contact = EmergencyContact(
        user_id=user_id,
        name=payload.name.strip(),
        phone=payload.phone.strip(),
        relationship_label=payload.relationship_label.strip(),
        priority=payload.priority,
        notify_on_sos=payload.notify_on_sos,
    )
    db.add(contact)
    db.commit()
    db.refresh(contact)
    return contact


def _delete_contact_impl(contact_id: str, db: Session, user_id: str) -> None:
    contact = (
        db.query(EmergencyContact)
        .filter(EmergencyContact.id == contact_id, EmergencyContact.user_id == user_id)
        .first()
    )
    if contact is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Emergency contact not found")
    db.delete(contact)
    db.commit()


@router.get("/me/contacts", response_model=List[EmergencyContactOut])
def list_emergency_contacts(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return _list_contacts_impl(db, current_user.id)


@router.post("/me/contacts", response_model=EmergencyContactOut, status_code=status.HTTP_201_CREATED)
def add_emergency_contact(
    payload: EmergencyContactCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return _add_contact_impl(payload, db, current_user.id)


@router.delete("/me/contacts/{contact_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_emergency_contact(
    contact_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    _delete_contact_impl(contact_id, db, current_user.id)
    return None


@contacts_router.get("", response_model=List[EmergencyContactOut])
def list_contacts_alias(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return _list_contacts_impl(db, current_user.id)


@contacts_router.post("", response_model=EmergencyContactOut, status_code=status.HTTP_201_CREATED)
def add_contact_alias(
    payload: EmergencyContactCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return _add_contact_impl(payload, db, current_user.id)


@contacts_router.delete("/{contact_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_contact_alias(
    contact_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    _delete_contact_impl(contact_id, db, current_user.id)
    return None


@router.post("/me/device-tokens", status_code=status.HTTP_201_CREATED)
def register_device_token(
    payload: DeviceTokenRegisterRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    now = datetime.now(timezone.utc)
    existing = db.query(DeviceToken).filter(DeviceToken.token == payload.token).first()
    if existing:
        existing.user_id = current_user.id
        existing.platform = payload.platform
        existing.is_active = True
        existing.last_seen_at = now
        db.commit()
        return {"status": "updated", "token_id": existing.id}

    token_row = DeviceToken(
        user_id=current_user.id,
        token=payload.token,
        platform=payload.platform,
        is_active=True,
        last_seen_at=now,
    )
    db.add(token_row)
    db.commit()
    db.refresh(token_row)
    return {"status": "registered", "token_id": token_row.id}
