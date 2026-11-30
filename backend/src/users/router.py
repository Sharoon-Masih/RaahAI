# backend/src/users/router.py
from __future__ import annotations

import uuid
from typing import Optional

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.dependencies import get_current_user, get_db, require_roles
from backend.src.common.pagination import PaginatedResponse, build_pagination_meta
from backend.src.users import service
from backend.src.users.model import User, UserRole
from backend.src.users.schema import (
    CreateStaffRequest,
    UpdateMeRequest,
    UpdateUserStatusRequest,
    UserResponse,
)

router = APIRouter(prefix="/users", tags=["Users"])


@router.get("/me", response_model=UserResponse)
async def get_me(current_user: User = Depends(get_current_user)) -> UserResponse:
    return UserResponse.model_validate(current_user)


@router.patch("/me", response_model=UserResponse)
async def update_my_profile(
    req: UpdateMeRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> UserResponse:
    updated = await service.update_me(db, current_user, req)
    return UserResponse.model_validate(updated)


@router.post(
    "/staff",
    response_model=UserResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Admin: create RECEPTION or ADMIN staff user",
)
async def create_staff(
    req: CreateStaffRequest,
    _: User = Depends(require_roles(UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> UserResponse:
    staff = await service.create_staff_user(db, req)
    return UserResponse.model_validate(staff)


@router.get(
    "",
    response_model=PaginatedResponse[UserResponse],
    summary="Admin: list users with optional role filter",
)
async def list_all_users(
    role: Optional[UserRole] = Query(default=None),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=20, ge=1, le=100),
    _: User = Depends(require_roles(UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> PaginatedResponse[UserResponse]:
    users, total = await service.list_users(db, role=role, page=page, limit=limit)
    return PaginatedResponse(
        pagination=build_pagination_meta(page, limit, total),
        data=[UserResponse.model_validate(u) for u in users],
    )


@router.patch(
    "/{user_id}/status",
    response_model=UserResponse,
    summary="Admin: activate or deactivate a user account",
)
async def update_user_status(
    user_id: uuid.UUID,
    req: UpdateUserStatusRequest,
    _: User = Depends(require_roles(UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> UserResponse:
    updated = await service.set_user_active(db, user_id, req.is_active)
    return UserResponse.model_validate(updated)
