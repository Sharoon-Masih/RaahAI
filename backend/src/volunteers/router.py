# backend/src/volunteers/router.py
from __future__ import annotations

import uuid
from typing import Optional

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.dependencies import get_db, require_roles
from backend.src.common.pagination import PaginatedResponse, build_pagination_meta
from backend.src.users.model import User, UserRole
from backend.src.volunteers import service
from backend.src.volunteers.schema import (
    CreateVolunteerAccountRequest,
    CreateVolunteerRequest,
    UpdateVolunteerRequest,
    VolunteerResponse,
)

router = APIRouter(prefix="/volunteers", tags=["Volunteers"])


@router.post(
    "",
    response_model=VolunteerResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Reception/Admin: create a new volunteer",
)
async def create_volunteer(
    req: CreateVolunteerRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> VolunteerResponse:
    vol = await service.create_volunteer(db, req, created_by_id=current_user.id)
    return VolunteerResponse.model_validate(vol)


@router.get(
    "",
    response_model=PaginatedResponse[VolunteerResponse],
    summary="Reception/Admin: list volunteers with availability and city filters",
)
async def list_volunteers(
    city: Optional[str] = Query(default=None),
    available: Optional[bool] = Query(default=None),
    search: Optional[str] = Query(default=None),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=20, ge=1, le=100),
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> PaginatedResponse[VolunteerResponse]:
    rows, total = await service.list_volunteers(
        db, city=city, available=available, search=search, page=page, limit=limit
    )
    return PaginatedResponse(
        pagination=build_pagination_meta(page, limit, total),
        data=[VolunteerResponse.model_validate(v) for v in rows],
    )


@router.get(
    "/{volunteer_id}",
    response_model=VolunteerResponse,
    summary="Reception/Admin: get volunteer details",
)
async def get_volunteer(
    volunteer_id: uuid.UUID,
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> VolunteerResponse:
    vol = await service.get_volunteer_by_id(db, volunteer_id)
    return VolunteerResponse.model_validate(vol)


@router.post(
    "/{volunteer_id}/account",
    response_model=VolunteerResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Reception/Admin: create VOLUNTEER login account for an existing volunteer",
)
async def create_volunteer_account(
    volunteer_id: uuid.UUID,
    req: CreateVolunteerAccountRequest,
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> VolunteerResponse:
    vol = await service.create_volunteer_login_account(db, volunteer_id, req)
    return VolunteerResponse.model_validate(vol)


@router.patch(
    "/{volunteer_id}",
    response_model=VolunteerResponse,
    summary="Reception/Admin: update volunteer details or availability",
)
async def update_volunteer(
    volunteer_id: uuid.UUID,
    req: UpdateVolunteerRequest,
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> VolunteerResponse:
    vol = await service.update_volunteer(db, volunteer_id, req)
    return VolunteerResponse.model_validate(vol)


@router.delete(
    "/{volunteer_id}",
    summary="Reception/Admin: deactivate a volunteer without active cases",
)
async def deactivate_volunteer(
    volunteer_id: uuid.UUID,
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> dict:
    return await service.delete_or_deactivate_volunteer(db, volunteer_id)
