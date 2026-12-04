# backend/src/applications/router.py
from __future__ import annotations

import uuid
from typing import Optional

from fastapi import APIRouter, Depends, Query, Request, status
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.applications import service
from backend.src.applications.model import SubmissionSource, WorkflowStatus
from backend.src.applications.schema import (
    ApplicationDetailResponse,
    ApplicationSummaryResponse,
    PublicSubmitApplicationRequest,
    PublicSubmitResponse,
    ResubmitApplicationRequest,
    SubmitApplicationRequest,
    SubmitApplicationResponse,
)
from backend.src.common.dependencies import get_current_user, get_db
from backend.src.common.pagination import PaginatedResponse, build_pagination_meta
from backend.src.common.rate_limit import enforce_public_submit_rate_limit
from backend.src.users.model import User

router = APIRouter(prefix="/applications", tags=["User Applications"])
public_router = APIRouter(prefix="/public/applications", tags=["Public Intake"])


@router.post(
    "",
    response_model=SubmitApplicationResponse,
    status_code=status.HTTP_201_CREATED,
    summary="User App: submit a new help application (queued for AI review)",
)
async def submit_application(
    req: SubmitApplicationRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> SubmitApplicationResponse:
    return await service.submit_application(
        db,
        req=req,
        submitted_by=current_user,
        source=SubmissionSource.USER_APP,
    )


@router.get(
    "/my",
    response_model=PaginatedResponse[ApplicationSummaryResponse],
    summary="User App: view my submitted applications and live status/objections",
)
async def list_my_applications(
    workflow_status: Optional[WorkflowStatus] = Query(default=None),
    crisis_type: Optional[str] = Query(default=None),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=20, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> PaginatedResponse[ApplicationSummaryResponse]:
    rows, total = await service.list_my_applications(
        db,
        user_id=current_user.id,
        workflow_status=workflow_status,
        crisis_type=crisis_type,
        page=page,
        limit=limit,
    )
    return PaginatedResponse(
        pagination=build_pagination_meta(page, limit, total),
        data=rows,
    )


@router.get(
    "/{application_id}",
    response_model=ApplicationDetailResponse,
    summary="User App: view full status, objection reasons, and assigned volunteer for my application",
)
async def get_my_application_detail(
    application_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.get_my_application_detail(
        db,
        application_id=application_id,
        current_user=current_user,
    )


@router.patch(
    "/{application_id}/resubmit",
    response_model=SubmitApplicationResponse,
    summary="User App: edit & resubmit an OBJECTION_RAISED application back to AI pipeline",
)
async def resubmit_my_application(
    application_id: uuid.UUID,
    req: ResubmitApplicationRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> SubmitApplicationResponse:
    return await service.resubmit_application(
        db,
        application_id=application_id,
        req=req,
        actor=current_user,
        is_reception=False,
    )


@public_router.post(
    "",
    response_model=PublicSubmitResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Public Intake: submit application without login (rate-limited by IP)",
)
async def submit_public_application(
    req: PublicSubmitApplicationRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
) -> PublicSubmitResponse:
    enforce_public_submit_rate_limit(request)
    return await service.submit_public_application(db, req=req)
