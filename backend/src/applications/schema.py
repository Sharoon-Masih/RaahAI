# backend/src/applications/schema.py
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from backend.src.ai_pipeline.contracts import CrisisType
from backend.src.ai_pipeline.schema import AIAssessmentResponse, AgentTraceResponse
from backend.src.applications.model import ObjectionSource, SubmissionSource, WorkflowStatus
from backend.src.dispatches.schema import DispatchResponse


def _normalize_crisis_input(v: object) -> object:
    if isinstance(v, str):
        cleaned = v.strip().lower()
        return cleaned or None
    return v


class SubmitApplicationRequest(BaseModel):
    """Supports structured form fields, free-text raw_input, or both."""

    raw_input: Optional[str] = Field(default=None, max_length=10000)
    applicant_name: Optional[str] = Field(default=None, max_length=120)
    phone: Optional[str] = Field(default=None, max_length=20)
    location_text: Optional[str] = Field(default=None, max_length=255)
    crisis_type: Optional[CrisisType] = None
    family_size: Optional[int] = Field(default=1, ge=1, le=30)
    income_monthly: Optional[int] = Field(default=0, ge=0)
    description: Optional[str] = Field(default=None, max_length=8000)

    @field_validator("crisis_type", mode="before")
    @classmethod
    def normalize_crisis(cls, v: object) -> object:
        return _normalize_crisis_input(v)

    @model_validator(mode="after")
    def validate_has_content(self) -> "SubmitApplicationRequest":
        has_raw = bool(self.raw_input and self.raw_input.strip())
        has_desc = bool(self.description and self.description.strip())
        has_structured = bool(
            (self.applicant_name and self.applicant_name.strip())
            or (self.location_text and self.location_text.strip())
            or self.crisis_type is not None
        )
        if not (has_raw or has_desc or has_structured):
            raise ValueError("Application must provide raw_input, description, or structured details.")
        return self


class ResubmitApplicationRequest(BaseModel):
    raw_input: Optional[str] = Field(default=None, max_length=10000)
    applicant_name: Optional[str] = Field(default=None, max_length=120)
    phone: Optional[str] = Field(default=None, max_length=20)
    location_text: Optional[str] = Field(default=None, max_length=255)
    crisis_type: Optional[CrisisType] = None
    family_size: Optional[int] = Field(default=None, ge=1, le=30)
    income_monthly: Optional[int] = Field(default=None, ge=0)
    description: Optional[str] = Field(default=None, max_length=8000)
    clarification_note: Optional[str] = Field(default=None, max_length=4000)

    @field_validator("crisis_type", mode="before")
    @classmethod
    def normalize_crisis(cls, v: object) -> object:
        return _normalize_crisis_input(v)

    @model_validator(mode="after")
    def validate_any_update(self) -> "ResubmitApplicationRequest":
        fields = [
            self.raw_input,
            self.applicant_name,
            self.phone,
            self.location_text,
            self.crisis_type,
            self.family_size,
            self.income_monthly,
            self.description,
            self.clarification_note,
        ]
        if all(v is None or (isinstance(v, str) and not v.strip()) for v in fields):
            raise ValueError("Provide at least one updated field or clarification_note to resubmit.")
        return self


class StatusLogResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    from_status: Optional[str] = None
    to_status: str
    changed_by_id: Optional[uuid.UUID] = None
    note: Optional[str] = None
    created_at: datetime


class ApplicationSummaryResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    ticket_id: str
    submission_source: SubmissionSource
    workflow_status: WorkflowStatus
    applicant_name: Optional[str] = None
    phone: Optional[str] = None
    location_normalized: Optional[str] = None
    crisis_type: Optional[str] = None
    family_size: int
    income_monthly: int
    objection_source: Optional[ObjectionSource] = None
    objection_reasons: list[str]
    resubmission_count: int
    severity_score: Optional[float] = None
    severity_level: Optional[str] = None
    time_sensitivity: Optional[str] = None
    assigned_volunteer_name: Optional[str] = None
    created_at: datetime
    updated_at: datetime


class ApplicationDetailResponse(ApplicationSummaryResponse):
    applicant_user_id: Optional[uuid.UUID] = None
    submitted_by_user_id: uuid.UUID
    raw_input: str
    location_raw: Optional[str] = None
    has_children: bool
    medical_emergency: bool
    language_detected: Optional[str] = None
    description_original: str
    description_en: str
    objection_raised_at: Optional[datetime] = None
    last_resubmitted_at: Optional[datetime] = None
    reviewed_by_id: Optional[uuid.UUID] = None
    reviewed_at: Optional[datetime] = None
    admin_notes: Optional[str] = None
    rejection_reason: Optional[str] = None
    ai_assessment: Optional[AIAssessmentResponse] = None
    active_dispatch: Optional[DispatchResponse] = None
    status_logs: list[StatusLogResponse] = Field(default_factory=list)
    agent_traces: list[AgentTraceResponse] = Field(default_factory=list)


class SubmitApplicationResponse(BaseModel):
    success: bool = True
    message: str
    application_id: uuid.UUID
    ticket_id: str
    workflow_status: WorkflowStatus
    is_duplicate: bool = False


class PublicSubmitApplicationRequest(BaseModel):
    applicant_name: Optional[str] = Field(default=None, max_length=120)
    phone: str = Field(..., min_length=7, max_length=20)
    location_text: str = Field(..., min_length=2, max_length=255)
    crisis_type: Optional[CrisisType] = None
    family_size: Optional[int] = Field(default=1, ge=1, le=30)
    income_monthly: Optional[int] = Field(default=0, ge=0)
    raw_input: Optional[str] = Field(default=None, max_length=10000)
    description: Optional[str] = Field(default=None, max_length=8000)

    @field_validator("crisis_type", mode="before")
    @classmethod
    def normalize_crisis(cls, v: object) -> object:
        return _normalize_crisis_input(v)

    @model_validator(mode="after")
    def require_description_or_raw(self) -> "PublicSubmitApplicationRequest":
        if not (self.raw_input and self.raw_input.strip()) and not (self.description and self.description.strip()):
            raise ValueError("Either description or raw_input is required.")
        return self


class PublicSubmitResponse(BaseModel):
    success: bool = True
    application_id: uuid.UUID
    ticket_id: str
    workflow_status: WorkflowStatus
    message: str
