# backend/src/ai_pipeline/model.py
from __future__ import annotations

import uuid
from datetime import datetime
from enum import Enum

from sqlalchemy import Boolean, DateTime, Float, ForeignKey, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from backend.src.database.base import Base, TimestampMixin, UUIDMixin, utcnow
from backend.src.database.types import PortableJSON, PortableUUID, portable_enum


class PipelineStatus(str, Enum):
    QUEUED = "QUEUED"
    RUNNING = "RUNNING"
    COMPLETED = "COMPLETED"
    PARTIAL = "PARTIAL"
    FAILED = "FAILED"


class AIAssessment(Base, UUIDMixin, TimestampMixin):
    __tablename__ = "ai_assessments"

    application_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("applications.id", ondelete="CASCADE"),
        unique=True,
        nullable=False,
        index=True,
    )
    pipeline_status: Mapped[PipelineStatus] = mapped_column(
        portable_enum(PipelineStatus, "pipeline_status"),
        default=PipelineStatus.QUEUED,
        nullable=False,
        index=True,
    )
    pipeline_stage: Mapped[str] = mapped_column(String(60), default="queued", nullable=False)
    queued_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utcnow,
        nullable=False,
        index=True,
    )

    # Validation Agent Output
    validation_status: Mapped[str | None] = mapped_column(String(30), nullable=True)
    validation_reasons: Mapped[list[str]] = mapped_column(PortableJSON, default=list, nullable=False)
    fraud_signals: Mapped[list[str]] = mapped_column(PortableJSON, default=list, nullable=False)

    # Severity & Impact Agent Output
    severity_score: Mapped[float | None] = mapped_column(Float, nullable=True, index=True)
    severity_level: Mapped[str | None] = mapped_column(String(20), nullable=True, index=True)
    time_sensitivity: Mapped[str | None] = mapped_column(String(20), nullable=True)
    key_insight: Mapped[str | None] = mapped_column(Text, nullable=True)
    scoring_breakdown: Mapped[dict | None] = mapped_column(PortableJSON, nullable=True)
    compound_crisis_detected: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    delay_consequence: Mapped[str | None] = mapped_column(Text, nullable=True)
    location_risk_factor: Mapped[str | None] = mapped_column(String(40), nullable=True)

    # Action & Recommendation Agent Output
    recommended_action_plan: Mapped[str | None] = mapped_column(Text, nullable=True)
    recommended_resource: Mapped[str | None] = mapped_column(Text, nullable=True)
    recommended_volunteer_profile: Mapped[str | None] = mapped_column(Text, nullable=True)
    recommended_volunteer_id: Mapped[uuid.UUID | None] = mapped_column(
        PortableUUID,
        ForeignKey("volunteers.id", ondelete="SET NULL"),
        nullable=True,
    )
    suggested_sms_draft: Mapped[str | None] = mapped_column(Text, nullable=True)

    # Diagnostics
    stage_errors: Mapped[list[str]] = mapped_column(PortableJSON, default=list, nullable=False)
    gemini_calls_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    processed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    application = relationship("Application", back_populates="ai_assessment")
    recommended_volunteer = relationship("Volunteer", foreign_keys=[recommended_volunteer_id])


class AgentTrace(Base, UUIDMixin):
    __tablename__ = "agent_traces"

    application_id: Mapped[uuid.UUID] = mapped_column(
        PortableUUID,
        ForeignKey("applications.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    run_number: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    agent_name: Mapped[str] = mapped_column(String(60), nullable=False)
    action: Mapped[str] = mapped_column(String(160), nullable=False)
    reasoning: Mapped[str] = mapped_column(Text, nullable=False)
    tool_calls: Mapped[list[str]] = mapped_column(PortableJSON, default=list, nullable=False)
    output_summary: Mapped[str] = mapped_column(Text, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utcnow,
        nullable=False,
    )

    application = relationship("Application", back_populates="agent_traces")
