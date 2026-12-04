# backend/src/notifications/model.py
from __future__ import annotations

import uuid
from datetime import datetime
from enum import Enum

from sqlalchemy import Boolean, DateTime, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from backend.src.database.base import Base, TimestampMixin, UUIDMixin, utcnow
from backend.src.database.types import PortableJSON, PortableUUID, portable_enum


class DevicePlatform(str, Enum):
    ANDROID = "ANDROID"
    IOS = "IOS"
    WEB = "WEB"


class NotificationEvent(str, Enum):
    OBJECTION_RAISED = "OBJECTION_RAISED"
    APPLICATION_APPROVED = "APPLICATION_APPROVED"
    APPLICATION_REJECTED = "APPLICATION_REJECTED"
    VOLUNTEER_ASSIGNED = "VOLUNTEER_ASSIGNED"
    TASK_ASSIGNED_TO_VOLUNTEER = "TASK_ASSIGNED_TO_VOLUNTEER"
    TASK_REOPENED_FOR_VOLUNTEER = "TASK_REOPENED_FOR_VOLUNTEER"
    CASE_COMPLETED = "CASE_COMPLETED"
    DELIVERY_SUBMITTED = "DELIVERY_SUBMITTED"
    AI_FAILED = "AI_FAILED"


class DeliveryStatus(str, Enum):
    PENDING = "PENDING"
    SENT = "SENT"
    FAILED = "FAILED"
    NO_DEVICE = "NO_DEVICE"
    MOCK = "MOCK"


class UserDevice(Base, UUIDMixin, TimestampMixin):
    __tablename__ = "user_devices"

    user_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    fcm_token: Mapped[str] = mapped_column(String(512), unique=True, nullable=False)
    platform: Mapped[DevicePlatform] = mapped_column(
        portable_enum(DevicePlatform, "device_platform"),
        nullable=False,
    )
    device_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    last_seen_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utcnow,
        nullable=False,
    )

    user = relationship("User", back_populates="devices")


class Notification(Base, UUIDMixin):
    __tablename__ = "notifications"

    user_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    application_id: Mapped[uuid.UUID | None] = mapped_column(
        PortableUUID,
        ForeignKey("applications.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    event_type: Mapped[NotificationEvent] = mapped_column(
        portable_enum(NotificationEvent, "notification_event"),
        nullable=False,
    )
    title: Mapped[str] = mapped_column(String(160), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    data: Mapped[dict] = mapped_column(PortableJSON, default=dict, nullable=False)
    delivery_status: Mapped[DeliveryStatus] = mapped_column(
        portable_enum(DeliveryStatus, "delivery_status"),
        default=DeliveryStatus.PENDING,
        nullable=False,
    )
    fcm_message_id: Mapped[str | None] = mapped_column(String(255), nullable=True)
    error_message: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_read: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False, index=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utcnow,
        nullable=False,
        index=True,
    )

    user = relationship("User", back_populates="notifications")
