# backend/src/reception/router.py
from __future__ import annotations

import uuid
from typing import Optional

from fastapi import APIRouter, Depends, File, Query, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.applications import service as app_service
from backend.src.applications.model import SubmissionSource, WorkflowStatus
from backend.src.applications.schema import (
    ApplicationDetailResponse,
    ApplicationSummaryResponse,
    ResubmitApplicationRequest,
    SubmitApplicationRequest,
    SubmitApplicationResponse,
)
from backend.src.common.dependencies import get_db, require_roles
from backend.src.common.pagination import PaginatedResponse, build_pagination_meta
from backend.src.reception import service
from backend.src.reception.schema import (
    ApproveApplicationRequest,
    AssignVolunteerRequest,
    BulkUploadResponse,
    CompleteApplicationRequest,
    RaiseObjectionRequest,
    RejectApplicationRequest,
    ReopenTaskRequest,
)
from backend.src.users.model import User, UserRole

router = APIRouter(prefix="/reception/applications", tags=["Reception & Admin Review"])
reception_root_router = APIRouter(prefix="/reception", tags=["Reception & Admin Review"])


@router.get(
    "",
    response_model=PaginatedResponse[ApplicationSummaryResponse],
    summary="Reception App: list & filter all applications (USER_APP vs RECEPTION)",
)
async def list_applications(
    submission_source: Optional[SubmissionSource] = Query(default=None),
    workflow_status: Optional[WorkflowStatus] = Query(default=None),
    severity_level: Optional[str] = Query(default=None),
    crisis_type: Optional[str] = Query(default=None),
    location: Optional[str] = Query(default=None),
    search: Optional[str] = Query(default=None),
    sort_by: str = Query(default="latest", pattern="^(latest|severity|urgency)$"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=20, ge=1, le=100),
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> PaginatedResponse[ApplicationSummaryResponse]:
    rows, total = await service.list_reception_applications(
        db,
        submission_source=submission_source,
        workflow_status=workflow_status,
        severity_level=severity_level,
        crisis_type=crisis_type,
        location=location,
        search=search,
        sort_by=sort_by,
        page=page,
        limit=limit,
    )
    return PaginatedResponse(
        pagination=build_pagination_meta(page, limit, total),
        data=rows,
    )


@router.post(
    "",
    response_model=SubmitApplicationResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Reception App: enter a walk-in/phone application on behalf of an applicant",
)
async def create_reception_application(
    req: SubmitApplicationRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> SubmitApplicationResponse:
    return await app_service.submit_application(
        db,
        req=req,
        submitted_by=current_user,
        source=SubmissionSource.RECEPTION,
    )


@router.get(
    "/{application_id}",
    response_model=ApplicationDetailResponse,
    summary="Reception App: view full case details, AI recommendations, and traces",
)
async def get_application_detail(
    application_id: uuid.UUID,
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.get_reception_application_detail(db, application_id)


@router.patch(
    "/{application_id}/resubmit",
    response_model=SubmitApplicationResponse,
    summary="Reception App: edit & resubmit an OBJECTION_RAISED application",
)
async def reception_resubmit_application(
    application_id: uuid.UUID,
    req: ResubmitApplicationRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> SubmitApplicationResponse:
    return await app_service.resubmit_application(
        db,
        application_id=application_id,
        req=req,
        actor=current_user,
        is_reception=True,
    )


@router.post(
    "/{application_id}/approve",
    response_model=ApplicationDetailResponse,
    summary="Reception/Admin: approve application (with optional volunteer assignment) & notify user",
)
async def approve_application(
    application_id: uuid.UUID,
    req: ApproveApplicationRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.approve_application(
        db,
        application_id=application_id,
        req=req,
        reviewer=current_user,
    )


@router.post(
    "/{application_id}/assign-volunteer",
    response_model=ApplicationDetailResponse,
    summary="Reception/Admin: assign or reassign a volunteer & notify user",
)
async def assign_volunteer(
    application_id: uuid.UUID,
    req: AssignVolunteerRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.assign_volunteer(
        db,
        application_id=application_id,
        req=req,
        reviewer=current_user,
    )


@router.post(
    "/{application_id}/raise-objection",
    response_model=ApplicationDetailResponse,
    summary="Reception/Admin: manually raise objection for missing info & notify user",
)
async def raise_objection(
    application_id: uuid.UUID,
    req: RaiseObjectionRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.raise_objection(
        db,
        application_id=application_id,
        req=req,
        reviewer=current_user,
    )


@router.post(
    "/{application_id}/reject",
    response_model=ApplicationDetailResponse,
    summary="Reception/Admin: reject application with reason & notify user",
)
async def reject_application(
    application_id: uuid.UUID,
    req: RejectApplicationRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.reject_application(
        db,
        application_id=application_id,
        req=req,
        reviewer=current_user,
    )


@router.post(
    "/{application_id}/complete",
    response_model=ApplicationDetailResponse,
    summary="Reception/Admin: verify delivery and mark case COMPLETED & notify user",
)
async def complete_application(
    application_id: uuid.UUID,
    req: CompleteApplicationRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.complete_application(
        db,
        application_id=application_id,
        req=req,
        reviewer=current_user,
    )


@router.post(
    "/{application_id}/reopen-task",
    response_model=ApplicationDetailResponse,
    summary="Reception/Admin: reopen DELIVERY_SUBMITTED task back to IN_PROGRESS & notify volunteer",
)
async def reopen_task(
    application_id: uuid.UUID,
    req: ReopenTaskRequest,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> ApplicationDetailResponse:
    return await service.reopen_delivery_task(
        db,
        application_id=application_id,
        req=req,
        reviewer=current_user,
    )


@router.post(
    "/{application_id}/requeue-ai",
    summary="Reception/Admin: re-queue an application for AI pipeline processing",
)
async def requeue_ai(
    application_id: uuid.UUID,
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> dict:
    return await service.requeue_ai_processing(
        db,
        application_id=application_id,
        reviewer=current_user,
    )


@reception_root_router.post(
    "/bulk-upload",
    response_model=BulkUploadResponse,
    summary="Reception/Admin: bulk import applications from CSV or XLSX spreadsheet",
)
async def bulk_upload(
    file: UploadFile = File(...),
    current_user: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> BulkUploadResponse:
    return await service.bulk_upload_applications(db, file=file, reviewer=current_user)
