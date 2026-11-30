# backend/src/volunteers/schema.py
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field


class CreateVolunteerRequest(BaseModel):
    full_name: str = Field(..., min_length=2, max_length=120)
    phone: str = Field(..., min_length=7, max_length=20)
    email: Optional[str] = Field(default=None, max_length=255)
    city: str = Field(..., min_length=2, max_length=80)
    area: Optional[str] = Field(default=None, max_length=120)
    skills: list[str] = Field(default_factory=list)
    is_available: bool = True
    password: Optional[str] = Field(
        default=None,
        min_length=6,
        max_length=128,
        description="Optional password to immediately create a VOLUNTEER login account.",
    )


class CreateVolunteerAccountRequest(BaseModel):
    password: str = Field(..., min_length=6, max_length=128)


class UpdateVolunteerRequest(BaseModel):
    full_name: Optional[str] = Field(default=None, min_length=2, max_length=120)
    phone: Optional[str] = Field(default=None, min_length=7, max_length=20)
    email: Optional[str] = Field(default=None, max_length=255)
    city: Optional[str] = Field(default=None, min_length=2, max_length=80)
    area: Optional[str] = Field(default=None, max_length=120)
    skills: Optional[list[str]] = None
    is_available: Optional[bool] = None


class VolunteerResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: Optional[uuid.UUID] = None
    full_name: str
    phone: str
    email: Optional[str] = None
    city: str
    area: Optional[str] = None
    skills: list[str]
    is_available: bool
    active_assignments_count: int
    created_at: datetime
