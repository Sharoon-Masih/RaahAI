# backend/src/auth/router.py
from __future__ import annotations

from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.auth import service
from backend.src.auth.schema import (
    LoginRequest,
    LogoutRequest,
    RefreshRequest,
    RegisterRequest,
    TokenResponse,
)
from backend.src.common.dependencies import get_current_user, get_db
from backend.src.users.model import User

router = APIRouter(prefix="/auth", tags=["Authentication"])


@router.post(
    "/register",
    response_model=TokenResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Register a new Applicant user (User App)",
)
async def register(
    req: RegisterRequest,
    db: AsyncSession = Depends(get_db),
) -> TokenResponse:
    return await service.register_applicant(db, req)


@router.post(
    "/login",
    response_model=TokenResponse,
    summary="Login with email or phone + password (User App & Reception App)",
)
async def login(
    req: LoginRequest,
    db: AsyncSession = Depends(get_db),
) -> TokenResponse:
    return await service.login(db, req)


@router.post(
    "/refresh",
    response_model=TokenResponse,
    summary="Rotate refresh token for a fresh access token",
)
async def refresh(
    req: RefreshRequest,
    db: AsyncSession = Depends(get_db),
) -> TokenResponse:
    return await service.refresh_session(db, req)


@router.post(
    "/logout",
    status_code=status.HTTP_200_OK,
    summary="Revoke refresh token and optionally deactivate FCM device token",
)
async def logout(
    req: LogoutRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> dict:
    await service.logout(db, current_user, req)
    return {"success": True, "message": "Logged out successfully."}
