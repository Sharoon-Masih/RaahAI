# backend/src/applications/model.py
from __future__ import annotations

import uuid
from datetime import datetime
from enum import Enum

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from backend.src.database.base import Base, TimestampMixin, UUIDMixin, utcnow
from backend.src.database.types import PortableJSON, PortableUUID, portable_enum


class SubmissionSource(str, Enum):
    USER_APP = "USER_APP"
    RECEPTION = "RECEPTION"


class WorkflowStatus(str, Enum):
    SUBMITTED = "SUBMITTED"
    AI_PROCESSING = "AI_PROCESSING"
    OBJECTION_RAISED = "OBJECTION_RAISED"
    PENDING_REVIEW = "PENDING_REVIEW"
    APPROVED = "APPROVED"
    ASSIGNED = "ASSIGNED"
    IN_PROGRESS = "IN_PROGRESS"
    DELIVERY_SUBMITTED = "DELIVERY_SUBMITTED"
    COMPLETED = "COMPLETED"
    REJECTED = "REJECTED"
    AI_FAILED = "AI_FAILED"


class ObjectionSource(str, Enum):
    AI = "AI"
    RECEPTION = "RECEPTION"


class Application(Base, UUIDMixin, TimestampMixin):
    __tablename__ = "applications"

    ticket_id: Mapped[str] = mapped_column(String(40), unique=True, nullable=False, index=True)

    # Ownership & Source
    applicant_user_id: Mapped[uuid.UUID | None] = mapped_column(
        PortableUUID,
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    submitted_by_user_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    submission_source: Mapped[SubmissionSource] = mapped_column(
        portable_enum(SubmissionSource, "submission_source"),
        nullable=False,
        index=True,
    )

    # Raw & Deduplication
    raw_input: Mapped[str] = mapped_column(Text, nullable=False)
    dedup_hash: Mapped[str | None] = mapped_column(String(64), nullable=True, index=True)

    # Extracted / Structured Case Data
    applicant_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    phone: Mapped[str | None] = mapped_column(String(20), nullable=True, index=True)
    location_raw: Mapped[str | None] = mapped_column(String(255), nullable=True)
    location_normalized: Mapped[str | None] = mapped_column(String(100), nullable=True, index=True)
    crisis_type: Mapped[str | None] = mapped_column(String(40), nullable=True, index=True)
    family_size: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    income_monthly: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    has_children: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    medical_emergency: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    language_detected: Mapped[str | None] = mapped_column(String(30), nullable=True)
    description_original: Mapped[str] = mapped_column(Text, nullable=False)
    description_en: Mapped[str] = mapped_column(Text, default="", nullable=False)

    # Workflow Lifecycle & Objections
    workflow_status: Mapped[WorkflowStatus] = mapped_column(
        portable_enum(WorkflowStatus, "workflow_status"),
        default=WorkflowStatus.SUBMITTED,
        nullable=False,
        index=True,
    )
    objection_source: Mapped[ObjectionSource | None] = mapped_column(
        portable_enum(ObjectionSource, "objection_source"),
        nullable=True,
    )
    objection_reasons: Mapped[list[str]] = mapped_column(PortableJSON, default=list, nullable=False)
    objection_raised_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    resubmission_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    last_resubmitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    # Reception / Admin Review Decision
    reviewed_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PortableUUID,
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    admin_notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    rejection_reason: Mapped[str | None] = mapped_column(Text, nullable=True)

    # Relationships
    applicant_user = relationship("User", foreign_keys=[applicant_user_id])
    submitted_by_user = relationship("User", foreign_keys=[submitted_by_user_id])
    reviewed_by_user = relationship("User", foreign_keys=[reviewed_by_id])
    ai_assessment = relationship(
        "AIAssessment",
        back_populates="application",
        uselist=False,
        cascade="all, delete-orphan",
    )
    agent_traces = relationship(
        "AgentTrace",
        back_populates="application",
        cascade="all, delete-orphan",
        order_by="AgentTrace.created_at",
    )
    dispatches = relationship(
        "Dispatch",
        back_populates="application",
        cascade="all, delete-orphan",
        order_by="Dispatch.assigned_at.desc()",
    )
    status_logs = relationship(
        "ApplicationStatusLog",
        back_populates="application",
        cascade="all, delete-orphan",
        order_by="ApplicationStatusLog.created_at",
    )


class ApplicationStatusLog(Base, UUIDMixin):
    __tablename__ = "application_status_logs"

    application_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("applications.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    from_status: Mapped[str | None] = mapped_column(String(40), nullable=True)
    to_status: Mapped[str] = mapped_column(String(40), nullable=False)
    changed_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PortableUUID,
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
    )
    note: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utcnow,
        nullable=False,
    )

    application = relationship("Application", back_populates="status_logs")
