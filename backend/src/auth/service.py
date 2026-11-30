# backend/src/auth/service.py
from __future__ import annotations

import uuid
from datetime import datetime, timezone

import jwt
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.auth.model import RefreshToken
from backend.src.auth.schema import LoginRequest, LogoutRequest, RefreshRequest, RegisterRequest, TokenResponse
from backend.src.common.config import settings
from backend.src.common.exceptions import UnauthorizedError
from backend.src.common.security import (
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_token,
    verify_password,
)
from backend.src.notifications.model import UserDevice
from backend.src.users import service as users_service
from backend.src.users.model import User, UserRole
from backend.src.users.schema import UserResponse


def _ensure_utc(dt: datetime) -> datetime:
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt


async def _issue_token_pair(db: AsyncSession, user: User) -> TokenResponse:
    access_token = create_access_token(user.id, user.role.value)
    raw_refresh, expires_at = create_refresh_token(user.id)

    db.add(
        RefreshToken(
            user_id=user.id,
            token_hash=hash_token(raw_refresh),
            expires_at=expires_at,
        )
    )
    await db.commit()
    await db.refresh(user)

    return TokenResponse(
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_in_minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES,
        user=UserResponse.model_validate(user),
    )


async def register_applicant(db: AsyncSession, req: RegisterRequest) -> TokenResponse:
    user = await users_service.create_user(
        db,
        full_name=req.full_name,
        email=req.email,
        phone=req.phone,
        password=req.password,
        role=UserRole.APPLICANT,
        city=req.city,
    )
    return await _issue_token_pair(db, user)


async def login(db: AsyncSession, req: LoginRequest) -> TokenResponse:
    user = await users_service.find_user_by_identifier(db, req.identifier)
    if not user or not verify_password(req.password, user.password_hash):
        raise UnauthorizedError("Invalid credentials.")
    if not user.is_active:
        raise UnauthorizedError("User account is deactivated.")
    return await _issue_token_pair(db, user)


async def refresh_session(db: AsyncSession, req: RefreshRequest) -> TokenResponse:
    try:
        payload = decode_token(req.refresh_token, expected_type="refresh")
        user_id = uuid.UUID(str(payload["sub"]))
    except (jwt.PyJWTError, KeyError, ValueError) as exc:
        raise UnauthorizedError(f"Invalid refresh token: {exc}")

    token_digest = hash_token(req.refresh_token)
    res = await db.execute(
        select(RefreshToken).where(
            RefreshToken.token_hash == token_digest,
            RefreshToken.user_id == user_id,
        )
    )
    stored = res.scalar_one_or_none()
    now = datetime.now(timezone.utc)
    if not stored or stored.revoked_at is not None or _ensure_utc(stored.expires_at) <= now:
        raise UnauthorizedError("Refresh token has expired or been revoked.")

    user = await users_service.get_user_by_id(db, user_id)
    if not user.is_active:
        raise UnauthorizedError("User account is deactivated.")

    # Rotate refresh token
    stored.revoked_at = now
    return await _issue_token_pair(db, user)


async def logout(db: AsyncSession, current_user: User, req: LogoutRequest) -> None:
    now = datetime.now(timezone.utc)
    if req.refresh_token:
        digest = hash_token(req.refresh_token)
        await db.execute(
            update(RefreshToken)
            .where(
                RefreshToken.token_hash == digest,
                RefreshToken.user_id == current_user.id,
                RefreshToken.revoked_at.is_(None),
            )
            .values(revoked_at=now)
        )
    if req.fcm_token:
        await db.execute(
            update(UserDevice)
            .where(
                UserDevice.fcm_token == req.fcm_token.strip(),
                UserDevice.user_id == current_user.id,
            )
            .values(is_active=False)
        )
    await db.commit()
