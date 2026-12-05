from datetime import datetime, timezone
import logging
from typing import Any, Dict, Optional

from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.enums import NotificationChannel, NotificationStatus
from app.models.models import DeviceToken, Notification

logger = logging.getLogger(__name__)

_firebase_initialized = False


def _ensure_firebase_app() -> bool:
    global _firebase_initialized
    settings = get_settings()
    if not settings.FCM_ENABLED or not settings.GOOGLE_APPLICATION_CREDENTIALS:
        return False
    if _firebase_initialized:
        return True
    try:
        import firebase_admin
        from firebase_admin import credentials

        if not firebase_admin._apps:
            cred = credentials.Certificate(settings.GOOGLE_APPLICATION_CREDENTIALS)
            firebase_admin.initialize_app(cred)
        _firebase_initialized = True
        return True
    except Exception as exc:
        logger.warning("Firebase Admin init failed; falling back gracefully: %s", exc)
        return False


def create_and_send_notification(
    db: Session,
    user_id: str,
    title: str,
    body: str,
    incident_id: Optional[str] = None,
    payload: Optional[Dict[str, Any]] = None,
    is_demo: bool = False,
    simulate_failure: bool = False,
) -> Notification:
    """
    Persist a notification and attempt delivery via FCM (if configured) or Demo/In-App channel.
    Notification failures are logged and recorded cleanly without breaking SOS dispatch.
    """
    settings = get_settings()
    now = datetime.now(timezone.utc)

    tokens = (
        db.query(DeviceToken)
        .filter(DeviceToken.user_id == user_id, DeviceToken.is_active.is_(True))
        .all()
    )

    if simulate_failure:
        notif = Notification(
            user_id=user_id,
            incident_id=incident_id,
            channel=NotificationChannel.FCM,
            status=NotificationStatus.FAILED,
            title=title,
            body=body,
            payload=payload,
            error_message="Simulated FCM gateway failure (logged for resilience)",
            created_at=now,
        )
        db.add(notif)
        return notif

    if is_demo or settings.DEMO_MODE or not settings.FCM_ENABLED:
        notif = Notification(
            user_id=user_id,
            incident_id=incident_id,
            channel=NotificationChannel.DEMO_SIMULATED if (is_demo or settings.DEMO_MODE) else NotificationChannel.IN_APP,
            status=NotificationStatus.SENT,
            title=title,
            body=body,
            payload=payload,
            created_at=now,
            sent_at=now,
        )
        db.add(notif)
        return notif

    # Production FCM delivery path
    if not tokens or not _ensure_firebase_app():
        notif = Notification(
            user_id=user_id,
            incident_id=incident_id,
            channel=NotificationChannel.IN_APP,
            status=NotificationStatus.SENT if not tokens else NotificationStatus.FAILED,
            title=title,
            body=body,
            payload=payload,
            error_message=None if not tokens else "FCM credentials unavailable; persisted in-app",
            created_at=now,
            sent_at=now if not tokens else None,
        )
        db.add(notif)
        return notif

    try:
        from firebase_admin import messaging

        str_data = {k: str(v) for k, v in (payload or {}).items()}
        multicast = messaging.MulticastMessage(
            notification=messaging.Notification(title=title, body=body),
            data=str_data,
            tokens=[t.token for t in tokens],
        )
        response = messaging.send_each_for_multicast(multicast)
        if response.success_count > 0:
            notif = Notification(
                user_id=user_id,
                incident_id=incident_id,
                channel=NotificationChannel.FCM,
                status=NotificationStatus.SENT,
                title=title,
                body=body,
                payload=payload,
                created_at=now,
                sent_at=now,
            )
        else:
            notif = Notification(
                user_id=user_id,
                incident_id=incident_id,
                channel=NotificationChannel.FCM,
                status=NotificationStatus.FAILED,
                title=title,
                body=body,
                payload=payload,
                error_message="All FCM device tokens rejected message",
                created_at=now,
            )
        db.add(notif)
        return notif
    except Exception as exc:
        logger.error("FCM delivery exception for user %s: %s", user_id, exc)
        notif = Notification(
            user_id=user_id,
            incident_id=incident_id,
            channel=NotificationChannel.FCM,
            status=NotificationStatus.FAILED,
            title=title,
            body=body,
            payload=payload,
            error_message=str(exc)[:480],
            created_at=now,
        )
        db.add(notif)
        return notif
