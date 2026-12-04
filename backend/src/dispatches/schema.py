# backend/src/dispatches/schema.py
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

from backend.src.dispatches.model import DispatchRecordStatus
from backend.src.volunteers.schema import VolunteerResponse


class DispatchResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    application_id: uuid.UUID
    volunteer_id: uuid.UUID
    assigned_by_id: uuid.UUID
    status: DispatchRecordStatus
    volunteer_instruction: Optional[str] = None
    sms_sent_text: Optional[str] = None
    assigned_at: datetime
    started_at: Optional[datetime] = None
    delivery_submitted_at: Optional[datetime] = None
    delivery_note: Optional[str] = None
    proof_url: Optional[str] = None
    verification_note: Optional[str] = None
    completed_at: Optional[datetime] = None
    volunteer: Optional[VolunteerResponse] = None


class SubmitCompletionRequest(BaseModel):
    delivery_note: str = Field(..., min_length=3, max_length=2000)
    proof_url: Optional[str] = Field(default=None, max_length=512)


class ProofUploadResponse(BaseModel):
    proof_url: str
    filename: str
    content_type: str
    size_bytes: int


class VolunteerTaskResponse(BaseModel):
    dispatch_id: uuid.UUID
    application_id: uuid.UUID
    ticket_id: str
    dispatch_status: DispatchRecordStatus
    workflow_status: str
    applicant_name: Optional[str] = None
    applicant_phone: Optional[str] = None
    location: Optional[str] = None
    crisis_type: Optional[str] = None
    family_size: int
    severity_level: Optional[str] = None
    severity_score: Optional[float] = None
    time_sensitivity: Optional[str] = None
    recommended_action_plan: Optional[str] = None
    recommended_resource: Optional[str] = None
    volunteer_instruction: Optional[str] = None
    assigned_at: datetime
    started_at: Optional[datetime] = None
    delivery_submitted_at: Optional[datetime] = None
    delivery_note: Optional[str] = None
    proof_url: Optional[str] = None
    verification_note: Optional[str] = None
    completed_at: Optional[datetime] = None
