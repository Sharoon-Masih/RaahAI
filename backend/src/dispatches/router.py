# backend/src/dispatches/router.py
from __future__ import annotations

import uuid
from typing import Optional

from fastapi import APIRouter, Depends, File, Query, Request, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.dependencies import get_db, require_roles
from backend.src.common.pagination import PaginatedResponse, build_pagination_meta
from backend.src.dispatches import service
from backend.src.dispatches.model import DispatchRecordStatus
from backend.src.dispatches.schema import (
    ProofUploadResponse,
    SubmitCompletionRequest,
    VolunteerTaskResponse,
)
from backend.src.users.model import User, UserRole

router = APIRouter(prefix="/volunteer/tasks", tags=["Volunteer Tasks"])


@router.get(
    "",
    response_model=PaginatedResponse[VolunteerTaskResponse],
    summary="Volunteer App: list tasks assigned to me",
)
async def list_my_tasks(
    status: Optional[DispatchRecordStatus] = Query(default=None),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=20, ge=1, le=100),
    current_user: User = Depends(require_roles(UserRole.VOLUNTEER)),
    db: AsyncSession = Depends(get_db),
) -> PaginatedResponse[VolunteerTaskResponse]:
    rows, total = await service.list_my_tasks(
        db, volunteer_user=current_user, status_filter=status, page=page, limit=limit
    )
    return PaginatedResponse(
        pagination=build_pagination_meta(page, limit, total),
        data=rows,
    )


@router.get(
    "/{dispatch_id}",
    response_model=VolunteerTaskResponse,
    summary="Volunteer App: view details of an assigned task",
)
async def get_task_detail(
    dispatch_id: uuid.UUID,
    current_user: User = Depends(require_roles(UserRole.VOLUNTEER)),
    db: AsyncSession = Depends(get_db),
) -> VolunteerTaskResponse:
    return await service.get_my_task_detail(
        db, dispatch_id=dispatch_id, volunteer_user=current_user
    )


@router.post(
    "/{dispatch_id}/start",
    response_model=VolunteerTaskResponse,
    summary="Volunteer App: mark assigned task as IN_PROGRESS",
)
async def start_task(
    dispatch_id: uuid.UUID,
    current_user: User = Depends(require_roles(UserRole.VOLUNTEER)),
    db: AsyncSession = Depends(get_db),
) -> VolunteerTaskResponse:
    return await service.start_task(
        db, dispatch_id=dispatch_id, volunteer_user=current_user
    )


@router.post(
    "/{dispatch_id}/upload-proof",
    response_model=ProofUploadResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Volunteer App: upload delivery proof image (JPEG/PNG/WEBP, max 10MB)",
)
async def upload_task_proof(
    dispatch_id: uuid.UUID,
    request: Request,
    file: UploadFile = File(...),
    current_user: User = Depends(require_roles(UserRole.VOLUNTEER)),
    db: AsyncSession = Depends(get_db),
) -> ProofUploadResponse:
    return await service.upload_task_proof(
        db,
        dispatch_id=dispatch_id,
        file=file,
        volunteer_user=current_user,
        base_url=str(request.base_url),
    )


@router.post(
    "/{dispatch_id}/submit-completion",
    response_model=VolunteerTaskResponse,
    summary="Volunteer App: submit delivery proof/note for Reception verification",
)
async def submit_task_completion(
    dispatch_id: uuid.UUID,
    req: SubmitCompletionRequest,
    current_user: User = Depends(require_roles(UserRole.VOLUNTEER)),
    db: AsyncSession = Depends(get_db),
) -> VolunteerTaskResponse:
    return await service.submit_task_completion(
        db, dispatch_id=dispatch_id, req=req, volunteer_user=current_user
    )
