import asyncio
from collections import defaultdict
import json
import logging
from typing import Any, Dict, Set

from fastapi import WebSocket

logger = logging.getLogger(__name__)


class WebSocketManager:
    """Manages authenticated WebSocket rooms for incidents, responders, and admins."""

    def __init__(self) -> None:
        self._rooms: Dict[str, Set[WebSocket]] = defaultdict(set)
        self._lock = asyncio.Lock()

    async def connect(self, room: str, websocket: WebSocket) -> None:
        await websocket.accept()
        async with self._lock:
            self._rooms[room].add(websocket)

    async def disconnect(self, room: str, websocket: WebSocket) -> None:
        async with self._lock:
            if room in self._rooms:
                self._rooms[room].discard(websocket)
                if not self._rooms[room]:
                    del self._rooms[room]

    async def broadcast_room(self, room: str, event: str, payload: Dict[str, Any]) -> int:
        message = json.dumps({"event": event, "room": room, "data": payload}, default=str)
        async with self._lock:
            targets = list(self._rooms.get(room, set()))
        sent = 0
        dead: list[WebSocket] = []
        for ws in targets:
            try:
                await ws.send_text(message)
                sent += 1
            except Exception as exc:
                logger.warning("WebSocket send failed on room %s: %s", room, exc)
                dead.append(ws)
        if dead:
            async with self._lock:
                for ws in dead:
                    self._rooms.get(room, set()).discard(ws)
        return sent

    async def broadcast_incident_update(self, incident_id: str, event: str, payload: Dict[str, Any]) -> None:
        await self.broadcast_room(f"incident:{incident_id}", event, payload)
        await self.broadcast_room("admin:monitoring", event, payload)

    async def broadcast_to_responder(self, responder_id: str, event: str, payload: Dict[str, Any]) -> None:
        await self.broadcast_room(f"responder:{responder_id}", event, payload)

    async def broadcast_to_user(self, user_id: str, event: str, payload: Dict[str, Any]) -> None:
        await self.broadcast_room(f"user:{user_id}", event, payload)


ws_manager = WebSocketManager()
