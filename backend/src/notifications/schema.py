# backend/src/notifications/schema.py
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

from backend.src.notifications.model import DeliveryStatus, DevicePlatform, NotificationEvent


class RegisterDeviceRequest(BaseModel):
    fcm_token: str = Field(..., min_length=10, max_length=512)
    platform: DevicePlatform
    device_name: Optional[str] = Field(default=None, max_length=120)


class DeviceResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: uuid.UUID
    fcm_token: str
    platform: DevicePlatform
    device_name: Optional[str] = None
    is_active: bool
    last_seen_at: datetime


class NotificationResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    application_id: Optional[uuid.UUID] = None
    event_type: NotificationEvent
    title: str
    body: str
    data: dict
    delivery_status: DeliveryStatus
    is_read: bool
    created_at: datetime
