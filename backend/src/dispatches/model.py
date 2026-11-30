# backend/src/dispatches/model.py
from __future__ import annotations

import uuid
from datetime import datetime
from enum import Enum

from sqlalchemy import DateTime, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from backend.src.database.base import Base, TimestampMixin, UUIDMixin, utcnow
from backend.src.database.types import PortableUUID, portable_enum


class DispatchRecordStatus(str, Enum):
    ASSIGNED = "ASSIGNED"
    IN_PROGRESS = "IN_PROGRESS"
    DELIVERY_SUBMITTED = "DELIVERY_SUBMITTED"
    COMPLETED = "COMPLETED"
    REASSIGNED = "REASSIGNED"
    CANCELLED = "CANCELLED"


class Dispatch(Base, UUIDMixin, TimestampMixin):
    __tablename__ = "dispatches"

    application_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("applications.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    # Portable across PostgreSQL & MySQL: holds application_id ONLY while active, NULL otherwise.
    # UNIQUE allows multiple NULLs in both Postgres & MySQL, enforcing 1 active dispatch per application.
    active_application_id: Mapped[uuid.UUID | None] = mapped_column(
        PortableUUID,
        unique=True,
        nullable=True,
    )
    volunteer_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("volunteers.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    assigned_by_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )
    status: Mapped[DispatchRecordStatus] = mapped_column(
        portable_enum(DispatchRecordStatus, "dispatch_record_status"),
        default=DispatchRecordStatus.ASSIGNED,
        nullable=False,
        index=True,
    )
    volunteer_instruction: Mapped[str | None] = mapped_column(Text, nullable=True)
    sms_sent_text: Mapped[str | None] = mapped_column(Text, nullable=True)
    assigned_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utcnow,
        nullable=False,
    )
    started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    delivery_submitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    delivery_note: Mapped[str | None] = mapped_column(Text, nullable=True)
    proof_url: Mapped[str | None] = mapped_column(String(512), nullable=True)
    verification_note: Mapped[str | None] = mapped_column(Text, nullable=True)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    application = relationship("Application", back_populates="dispatches")
    volunteer = relationship("Volunteer", back_populates="dispatches")
    assigned_by = relationship("User", foreign_keys=[assigned_by_id])
