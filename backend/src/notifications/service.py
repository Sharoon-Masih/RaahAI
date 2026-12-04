# backend/src/notifications/service.py
from __future__ import annotations

import uuid
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.exceptions import NotFoundError
from backend.src.notifications.fcm import send_push_to_tokens
from backend.src.notifications.model import (
    DeliveryStatus,
    Notification,
    NotificationEvent,
    UserDevice,
)
from backend.src.notifications.schema import RegisterDeviceRequest


async def register_device(
    db: AsyncSession,
    user_id: uuid.UUID,
    req: RegisterDeviceRequest,
) -> UserDevice:
    token = req.fcm_token.strip()
    now = datetime.now(timezone.utc)

    existing = (
        await db.execute(select(UserDevice).where(UserDevice.fcm_token == token))
    ).scalar_one_or_none()

    if existing:
        # Reassign to current user if a different account logged in on the same device
        existing.user_id = user_id
        existing.platform = req.platform
        existing.device_name = req.device_name
        existing.is_active = True
        existing.last_seen_at = now
        await db.commit()
        await db.refresh(existing)
        return existing

    device = UserDevice(
        user_id=user_id,
        fcm_token=token,
        platform=req.platform,
        device_name=req.device_name,
        is_active=True,
        last_seen_at=now,
    )
    db.add(device)
    await db.commit()
    await db.refresh(device)
    return device


async def deactivate_device(db: AsyncSession, user_id: uuid.UUID, fcm_token: str) -> dict:
    await db.execute(
        update(UserDevice)
        .where(UserDevice.user_id == user_id, UserDevice.fcm_token == fcm_token.strip())
        .values(is_active=False)
    )
    await db.commit()
    return {"success": True, "message": "Device unregistered."}


async def list_user_notifications(
    db: AsyncSession,
    user_id: uuid.UUID,
    unread_only: bool = False,
    page: int = 1,
    limit: int = 20,
) -> tuple[list[Notification], int, int]:
    filters = [Notification.user_id == user_id]
    if unread_only:
        filters.append(Notification.is_read.is_(False))

    total = int(
        (await db.execute(select(func.count(Notification.id)).where(*filters))).scalar_one() or 0
    )
    unread_count = int(
        (
            await db.execute(
                select(func.count(Notification.id)).where(
                    Notification.user_id == user_id,
                    Notification.is_read.is_(False),
                )
            )
        ).scalar_one()
        or 0
    )
    rows = (
        await db.execute(
            select(Notification)
            .where(*filters)
            .order_by(Notification.created_at.desc())
            .offset((page - 1) * limit)
            .limit(limit)
        )
    ).scalars().all()
    return list(rows), total, unread_count


async def mark_as_read(db: AsyncSession, user_id: uuid.UUID, notification_id: uuid.UUID) -> Notification:
    notif = (
        await db.execute(
            select(Notification).where(
                Notification.id == notification_id,
                Notification.user_id == user_id,
            )
        )
    ).scalar_one_or_none()
    if not notif:
        raise NotFoundError("Notification not found.")
    notif.is_read = True
    await db.commit()
    await db.refresh(notif)
    return notif


async def mark_all_as_read(db: AsyncSession, user_id: uuid.UUID) -> dict:
    await db.execute(
        update(Notification)
        .where(Notification.user_id == user_id, Notification.is_read.is_(False))
        .values(is_read=True)
    )
    await db.commit()
    return {"success": True, "message": "All notifications marked as read."}


async def notify_application_event(
    db: AsyncSession,
    *,
    user_id: Optional[uuid.UUID],
    application_id: uuid.UUID,
    ticket_id: str,
    event_type: NotificationEvent,
    title: str,
    body: str,
    extra_data: Optional[dict] = None,
) -> Optional[Notification]:
    """
    Create an in-app Notification row and send FCM push to all active devices of user_id.
    If user_id is None (e.g., walk-in Reception entry without a linked User App account), skips cleanly.
    """
    if user_id is None:
        return None

    payload = {
        "application_id": str(application_id),
        "ticket_id": ticket_id,
        "event_type": event_type.value,
        **({str(k): str(v) for k, v in extra_data.items()} if extra_data else {}),
    }

    devices = (
        await db.execute(
            select(UserDevice).where(
                UserDevice.user_id == user_id,
                UserDevice.is_active.is_(True),
            )
        )
    ).scalars().all()
    tokens = [d.fcm_token for d in devices]

    notif = Notification(
        user_id=user_id,
        application_id=application_id,
        event_type=event_type,
        title=title[:160],
        body=body,
        data=payload,
        delivery_status=DeliveryStatus.PENDING,
    )
    db.add(notif)
    await db.flush()

    fcm_res = await send_push_to_tokens(tokens=tokens, title=title, body=body, data=payload)
    notif.delivery_status = DeliveryStatus(fcm_res.status)
    notif.fcm_message_id = fcm_res.message_id
    notif.error_message = fcm_res.error

    if fcm_res.invalid_tokens:
        await db.execute(
            update(UserDevice)
            .where(UserDevice.fcm_token.in_(fcm_res.invalid_tokens))
            .values(is_active=False)
        )

    await db.commit()
    await db.refresh(notif)
    return notif


async def notify_staff_roles(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    ticket_id: str,
    event_type: NotificationEvent,
    title: str,
    body: str,
    extra_data: Optional[dict] = None,
) -> int:
    """Notify all active RECEPTION and ADMIN staff accounts."""
    from backend.src.users.model import User, UserRole

    staff_ids = (
        await db.execute(
            select(User.id).where(
                User.is_active.is_(True),
                User.role.in_([UserRole.RECEPTION, UserRole.ADMIN]),
            )
        )
    ).scalars().all()

    sent_count = 0
    for staff_id in staff_ids:
        await notify_application_event(
            db,
            user_id=staff_id,
            application_id=application_id,
            ticket_id=ticket_id,
            event_type=event_type,
            title=title,
            body=body,
            extra_data=extra_data,
        )
        sent_count += 1
    return sent_count
