# backend/src/reception/schema.py
from __future__ import annotations

import uuid
from typing import Optional

from pydantic import BaseModel, Field


class ApproveApplicationRequest(BaseModel):
    admin_notes: Optional[str] = Field(default=None, max_length=2000)
    volunteer_id: Optional[uuid.UUID] = Field(
        default=None,
        description="Optional volunteer UUID. If omitted, application becomes APPROVED without dispatch yet.",
    )
    volunteer_instruction: Optional[str] = Field(default=None, max_length=2000)
    sms_text: Optional[str] = Field(default=None, max_length=300)


class AssignVolunteerRequest(BaseModel):
    volunteer_id: uuid.UUID
    volunteer_instruction: Optional[str] = Field(default=None, max_length=2000)
    sms_text: Optional[str] = Field(default=None, max_length=300)


class RaiseObjectionRequest(BaseModel):
    reasons: list[str] = Field(..., min_length=1)
    admin_notes: Optional[str] = Field(default=None, max_length=2000)


class RejectApplicationRequest(BaseModel):
    reason: str = Field(..., min_length=3, max_length=2000)
    admin_notes: Optional[str] = Field(default=None, max_length=2000)


class CompleteApplicationRequest(BaseModel):
    completion_note: Optional[str] = Field(default=None, max_length=2000)


class ReopenTaskRequest(BaseModel):
    reason: str = Field(..., min_length=3, max_length=2000)
