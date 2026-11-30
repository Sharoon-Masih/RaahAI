# backend/src/notifications/router.py
from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.dependencies import get_current_user, get_db
from backend.src.common.pagination import build_pagination_meta
from backend.src.notifications import service
from backend.src.notifications.schema import (
    DeviceResponse,
    NotificationResponse,
    RegisterDeviceRequest,
)
from backend.src.users.model import User

router = APIRouter(prefix="/notifications", tags=["Notifications"])


@router.post(
    "/devices",
    response_model=DeviceResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Register or refresh FCM device token for push notifications",
)
async def register_device(
    req: RegisterDeviceRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> DeviceResponse:
    device = await service.register_device(db, current_user.id, req)
    return DeviceResponse.model_validate(device)


@router.delete(
    "/devices",
    summary="Unregister/deactivate an FCM device token",
)
async def unregister_device(
    fcm_token: str = Query(..., min_length=10),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> dict:
    return await service.deactivate_device(db, current_user.id, fcm_token)


@router.get(
    "",
    summary="List current user's notifications with unread count",
)
async def list_notifications(
    unread_only: bool = Query(default=False),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=20, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> dict:
    rows, total, unread_count = await service.list_user_notifications(
        db, current_user.id, unread_only=unread_only, page=page, limit=limit
    )
    return {
        "unread_count": unread_count,
        "pagination": build_pagination_meta(page, limit, total).model_dump(),
        "data": [NotificationResponse.model_validate(n).model_dump(mode="json") for n in rows],
    }


@router.patch(
    "/{notification_id}/read",
    response_model=NotificationResponse,
    summary="Mark a single notification as read",
)
async def mark_notification_read(
    notification_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> NotificationResponse:
    notif = await service.mark_as_read(db, current_user.id, notification_id)
    return NotificationResponse.model_validate(notif)


@router.post(
    "/read-all",
    summary="Mark all current user's notifications as read",
)
async def mark_all_read(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> dict:
    return await service.mark_all_as_read(db, current_user.id)
