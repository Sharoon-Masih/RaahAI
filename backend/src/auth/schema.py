# backend/src/auth/schema.py
from __future__ import annotations

from typing import Optional

from pydantic import BaseModel, Field, model_validator

from backend.src.users.schema import UserResponse


class RegisterRequest(BaseModel):
    full_name: str = Field(..., min_length=2, max_length=120)
    email: Optional[str] = Field(default=None, max_length=255)
    phone: Optional[str] = Field(default=None, max_length=20)
    password: str = Field(..., min_length=6, max_length=128)
    city: Optional[str] = Field(default=None, max_length=80)

    @model_validator(mode="after")
    def require_email_or_phone(self) -> "RegisterRequest":
        if not (self.email and self.email.strip()) and not (self.phone and self.phone.strip()):
            raise ValueError("Either email or phone must be provided.")
        return self


class LoginRequest(BaseModel):
    identifier: str = Field(..., min_length=3, description="Email address or phone number")
    password: str = Field(..., min_length=1)


class RefreshRequest(BaseModel):
    refresh_token: str = Field(..., min_length=10)


class LogoutRequest(BaseModel):
    refresh_token: Optional[str] = None
    fcm_token: Optional[str] = None


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in_minutes: int
    user: UserResponse
