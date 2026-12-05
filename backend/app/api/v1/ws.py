from fastapi import APIRouter, Query, WebSocket, WebSocketDisconnect, status

from app.core.security import PyJWTError, decode_token
import app.db.session as db_session
from app.models.enums import UserRole
from app.models.models import Dispatch, Incident, Responder, User
from app.services.websocket_manager import ws_manager

router = APIRouter(prefix="/ws", tags=["WebSockets"])


def _authenticate_ws_token(token: str | None) -> User | None:
    if not token:
        return None
    try:
        claims = decode_token(token)
        if claims.get("type") != "access":
            return None
        user_id = claims.get("sub")
        if not user_id:
            return None
    except PyJWTError:
        return None
    db = db_session.SessionLocal()
    try:
        user = db.get(User, user_id)
        if user and user.is_active:
            return user
        return None
    finally:
        db.close()


@router.websocket("/incidents/{incident_id}")
async def ws_incident_tracking(
    websocket: WebSocket,
    incident_id: str,
    token: str = Query(default=""),
):
    user = _authenticate_ws_token(token)
    if user is None:
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    db = db_session.SessionLocal()
    try:
        incident = db.get(Incident, incident_id)
        if incident is None:
            await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
            return
        authorized = user.role == UserRole.ADMIN or incident.reporter_id == user.id
        if not authorized and user.role == UserRole.RESPONDER:
            responder = db.query(Responder).filter(Responder.user_id == user.id).first()
            if responder is not None:
                authorized = (
                    db.query(Dispatch)
                    .filter(Dispatch.incident_id == incident.id, Dispatch.responder_id == responder.id)
                    .first()
                    is not None
                )
        if not authorized:
            await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
            return
    finally:
        db.close()

    room = f"incident:{incident_id}"
    await ws_manager.connect(room, websocket)
    await websocket.send_json({"event": "connected", "room": room, "user_id": user.id})
    try:
        while True:
            msg = await websocket.receive_text()
            if msg == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        await ws_manager.disconnect(room, websocket)


@router.websocket("/responder")
async def ws_responder_feed(
    websocket: WebSocket,
    token: str = Query(default=""),
):
    user = _authenticate_ws_token(token)
    if user is None or user.role != UserRole.RESPONDER:
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    db = db_session.SessionLocal()
    try:
        responder = db.query(Responder).filter(Responder.user_id == user.id).first()
        if responder is None:
            await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
            return
        room = f"responder:{responder.id}"
    finally:
        db.close()

    await ws_manager.connect(room, websocket)
    await websocket.send_json({"event": "connected", "room": room})
    try:
        while True:
            msg = await websocket.receive_text()
            if msg == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        await ws_manager.disconnect(room, websocket)


@router.websocket("/admin/monitoring")
async def ws_admin_monitoring(
    websocket: WebSocket,
    token: str = Query(default=""),
):
    user = _authenticate_ws_token(token)
    if user is None or user.role != UserRole.ADMIN:
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    room = "admin:monitoring"
    await ws_manager.connect(room, websocket)
    await websocket.send_json({"event": "connected", "room": room})
    try:
        while True:
            msg = await websocket.receive_text()
            if msg == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        await ws_manager.disconnect(room, websocket)
