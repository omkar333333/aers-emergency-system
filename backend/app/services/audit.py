from datetime import datetime, timedelta, timezone
from typing import Any, Optional
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.models import AuditLog


def record_audit_log(
    db: Session,
    action: str,
    resource_type: str,
    resource_id: Optional[str] = None,
    actor_id: Optional[str] = None,
    actor_role: Optional[str] = None,
    ip_address: Optional[str] = None,
    metadata: Optional[dict[str, Any]] = None,
) -> AuditLog:
    """Persist a security/operational audit log entry with retention expiry."""
    settings = get_settings()
    now = datetime.now(timezone.utc)
    entry = AuditLog(
        actor_id=actor_id,
        actor_role=actor_role,
        action=action,
        resource_type=resource_type,
        resource_id=resource_id,
        ip_address=ip_address,
        metadata_json=metadata,
        created_at=now,
        expires_at=now + timedelta(days=settings.AUDIT_LOG_RETENTION_DAYS),
    )
    db.add(entry)
    return entry
