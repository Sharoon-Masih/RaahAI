# backend/src/common/dependencies.py
# ============================================================
# FastAPI dependencies: DB session, JWT Auth, Role Guards.
# ============================================================

from __future__ import annotations

import uuid
from typing import Callable

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.exceptions import ForbiddenError, UnauthorizedError
from backend.src.common.security import decode_token
from backend.src.database.engine import get_db_session
from backend.src.users.model import User, UserRole

_bearer_scheme = HTTPBearer(auto_error=False)


async def get_db() -> AsyncSession:  # type: ignore[misc]
    async for session in get_db_session():
        yield session


async def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    db: AsyncSession = Depends(get_db),
) -> User:
    if credentials is None or not credentials.credentials:
        raise UnauthorizedError("Missing Bearer authentication token.")

    try:
        payload = decode_token(credentials.credentials, expected_type="access")
        user_id = uuid.UUID(str(payload["sub"]))
    except (jwt.PyJWTError, KeyError, ValueError) as exc:
        raise UnauthorizedError(f"Invalid or expired token: {exc}")

    result = await db.execute(select(User).where(User.id == user_id))
    user = result.scalar_one_or_none()
    if user is None or not user.is_active:
        raise UnauthorizedError("User account not found or deactivated.")
    return user


def require_roles(*allowed_roles: UserRole) -> Callable[..., User]:
    """Dependency factory enforcing RBAC role membership."""

    async def _guard(current_user: User = Depends(get_current_user)) -> User:
        if current_user.role not in allowed_roles:
            raise ForbiddenError(
                f"Role '{current_user.role.value}' is not permitted for this action."
            )
        return current_user

    return _guard
