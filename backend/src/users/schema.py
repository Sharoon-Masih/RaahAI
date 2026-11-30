# backend/src/users/schema.py
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field, model_validator

from backend.src.users.model import UserRole


def normalize_phone(raw: Optional[str]) -> Optional[str]:
    if raw is None:
        return None
    cleaned = raw.strip().replace(" ", "").replace("-", "").replace("(", "").replace(")", "")
    return cleaned or None


class UserResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    full_name: str
    email: Optional[str] = None
    phone: Optional[str] = None
    role: UserRole
    city: Optional[str] = None
    is_active: bool
    created_at: datetime


class UpdateMeRequest(BaseModel):
    full_name: Optional[str] = Field(default=None, min_length=2, max_length=120)
    city: Optional[str] = Field(default=None, max_length=80)
    phone: Optional[str] = Field(default=None, max_length=20)
    email: Optional[str] = Field(default=None, max_length=255)


class CreateStaffRequest(BaseModel):
    full_name: str = Field(..., min_length=2, max_length=120)
    email: Optional[str] = Field(default=None, max_length=255)
    phone: Optional[str] = Field(default=None, max_length=20)
    password: str = Field(..., min_length=6, max_length=128)
    role: UserRole = Field(default=UserRole.RECEPTION)
    city: Optional[str] = Field(default=None, max_length=80)

    @model_validator(mode="after")
    def validate_contact_and_role(self) -> "CreateStaffRequest":
        if not self.email and not self.phone:
            raise ValueError("Either email or phone must be provided.")
        if self.role == UserRole.APPLICANT:
            raise ValueError("Staff endpoint only creates RECEPTION or ADMIN accounts.")
        return self


class UpdateUserStatusRequest(BaseModel):
    is_active: bool
