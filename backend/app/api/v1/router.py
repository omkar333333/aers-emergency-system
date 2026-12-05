from fastapi import APIRouter

from app.api.v1 import (
    admin,
    analytics,
    auth,
    dispatch,
    incidents,
    ml,
    notifications,
    responders,
    users,
    ws,
)

api_router = APIRouter()
api_router.include_router(auth.router)
api_router.include_router(users.router)
api_router.include_router(users.contacts_router)
api_router.include_router(incidents.router)
api_router.include_router(responders.router)
api_router.include_router(dispatch.router)
api_router.include_router(ml.router)
api_router.include_router(analytics.router)
api_router.include_router(admin.router)
api_router.include_router(notifications.router)
api_router.include_router(ws.router)
