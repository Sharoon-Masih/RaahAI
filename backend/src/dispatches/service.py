# backend/src/dispatches/service.py
from __future__ import annotations

import uuid
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from fastapi import UploadFile

from backend.src.applications.model import Application, ApplicationStatusLog, WorkflowStatus
from backend.src.common.exceptions import AppError, ForbiddenError, NotFoundError
from backend.src.common.storage import save_proof_image
from backend.src.dispatches.model import Dispatch, DispatchRecordStatus
from backend.src.dispatches.schema import (
    ProofUploadResponse,
    SubmitCompletionRequest,
    VolunteerTaskResponse,
)
from backend.src.notifications import service as notification_service
from backend.src.notifications.model import NotificationEvent
from backend.src.users.model import User
from backend.src.volunteers.service import get_volunteer_by_user_id


def _to_task_response(dispatch: Dispatch) -> VolunteerTaskResponse:
    app = dispatch.application
    assessment = app.ai_assessment if app else None

    return VolunteerTaskResponse(
        dispatch_id=dispatch.id,
        application_id=dispatch.application_id,
        ticket_id=app.ticket_id if app else "",
        dispatch_status=dispatch.status,
        workflow_status=app.workflow_status.value if app else "",
        applicant_name=app.applicant_name if app else None,
        applicant_phone=app.phone if app else None,
        location=(app.location_normalized or app.location_raw) if app else None,
        crisis_type=app.crisis_type if app else None,
        family_size=app.family_size if app else 1,
        severity_level=assessment.severity_level if assessment else None,
        severity_score=assessment.severity_score if assessment else None,
        time_sensitivity=assessment.time_sensitivity if assessment else None,
        recommended_action_plan=assessment.recommended_action_plan if assessment else None,
        recommended_resource=assessment.recommended_resource if assessment else None,
        volunteer_instruction=dispatch.volunteer_instruction,
        assigned_at=dispatch.assigned_at,
        started_at=dispatch.started_at,
        delivery_submitted_at=dispatch.delivery_submitted_at,
        delivery_note=dispatch.delivery_note,
        proof_url=dispatch.proof_url,
        verification_note=dispatch.verification_note,
        completed_at=dispatch.completed_at,
    )


async def list_my_tasks(
    db: AsyncSession,
    *,
    volunteer_user: User,
    status_filter: Optional[DispatchRecordStatus] = None,
    page: int = 1,
    limit: int = 20,
) -> tuple[list[VolunteerTaskResponse], int]:
    volunteer = await get_volunteer_by_user_id(db, volunteer_user.id)
    filters = [Dispatch.volunteer_id == volunteer.id]
    if status_filter is not None:
        filters.append(Dispatch.status == status_filter)

    total = int(
        (await db.execute(select(func.count(Dispatch.id)).where(*filters))).scalar_one() or 0
    )
    rows = (
        await db.execute(
            select(Dispatch)
            .options(
                selectinload(Dispatch.application).selectinload(Application.ai_assessment)
            )
            .where(*filters)
            .order_by(Dispatch.assigned_at.desc())
            .offset((page - 1) * limit)
            .limit(limit)
        )
    ).scalars().all()

    return [_to_task_response(d) for d in rows], total


async def _load_owned_dispatch(
    db: AsyncSession,
    *,
    dispatch_id: uuid.UUID,
    volunteer_user: User,
) -> Dispatch:
    volunteer = await get_volunteer_by_user_id(db, volunteer_user.id)
    stmt = (
        select(Dispatch)
        .options(
            selectinload(Dispatch.application).selectinload(Application.ai_assessment)
        )
        .where(Dispatch.id == dispatch_id)
        .execution_options(populate_existing=True)
    )
    dispatch = (await db.execute(stmt)).scalar_one_or_none()
    if not dispatch:
        raise NotFoundError(f"Task '{dispatch_id}' not found.")
    if dispatch.volunteer_id != volunteer.id:
        raise ForbiddenError("You can only view or update tasks assigned to you.")
    return dispatch


async def get_my_task_detail(
    db: AsyncSession,
    *,
    dispatch_id: uuid.UUID,
    volunteer_user: User,
) -> VolunteerTaskResponse:
    dispatch = await _load_owned_dispatch(db, dispatch_id=dispatch_id, volunteer_user=volunteer_user)
    return _to_task_response(dispatch)


async def start_task(
    db: AsyncSession,
    *,
    dispatch_id: uuid.UUID,
    volunteer_user: User,
) -> VolunteerTaskResponse:
    dispatch = await _load_owned_dispatch(db, dispatch_id=dispatch_id, volunteer_user=volunteer_user)
    if dispatch.status != DispatchRecordStatus.ASSIGNED:
        raise AppError(f"Only ASSIGNED tasks can be started (current: {dispatch.status.value}).")

    now = datetime.now(timezone.utc)
    app = dispatch.application
    prev_status = app.workflow_status.value

    dispatch.status = DispatchRecordStatus.IN_PROGRESS
    dispatch.started_at = now
    app.workflow_status = WorkflowStatus.IN_PROGRESS

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status,
            to_status=WorkflowStatus.IN_PROGRESS.value,
            changed_by_id=volunteer_user.id,
            note="Volunteer started field delivery.",
        )
    )
    await db.commit()

    refreshed = await _load_owned_dispatch(db, dispatch_id=dispatch_id, volunteer_user=volunteer_user)
    return _to_task_response(refreshed)


async def submit_task_completion(
    db: AsyncSession,
    *,
    dispatch_id: uuid.UUID,
    req: SubmitCompletionRequest,
    volunteer_user: User,
) -> VolunteerTaskResponse:
    dispatch = await _load_owned_dispatch(db, dispatch_id=dispatch_id, volunteer_user=volunteer_user)
    if dispatch.status not in (DispatchRecordStatus.ASSIGNED, DispatchRecordStatus.IN_PROGRESS):
        raise AppError(
            f"Completion can only be submitted for ASSIGNED or IN_PROGRESS tasks (current: {dispatch.status.value})."
        )

    now = datetime.now(timezone.utc)
    app = dispatch.application
    prev_status = app.workflow_status.value

    dispatch.status = DispatchRecordStatus.DELIVERY_SUBMITTED
    dispatch.delivery_submitted_at = now
    dispatch.delivery_note = req.delivery_note.strip()
    dispatch.proof_url = req.proof_url.strip() if req.proof_url else None
    app.workflow_status = WorkflowStatus.DELIVERY_SUBMITTED

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status,
            to_status=WorkflowStatus.DELIVERY_SUBMITTED.value,
            changed_by_id=volunteer_user.id,
            note=f"Volunteer submitted delivery for Reception verification: {dispatch.delivery_note}",
        )
    )
    await db.commit()

    volunteer = await get_volunteer_by_user_id(db, volunteer_user.id)
    await notification_service.notify_staff_roles(
        db,
        application_id=app.id,
        ticket_id=app.ticket_id,
        event_type=NotificationEvent.DELIVERY_SUBMITTED,
        title=f"Delivery Proof Submitted: {app.ticket_id}",
        body=f"Volunteer {volunteer.full_name} submitted delivery proof for ticket {app.ticket_id}. Please review and verify.",
        extra_data={
            "dispatch_id": str(dispatch.id),
            "volunteer_name": volunteer.full_name,
            "workflow_status": WorkflowStatus.DELIVERY_SUBMITTED.value,
        },
    )

    refreshed = await _load_owned_dispatch(db, dispatch_id=dispatch_id, volunteer_user=volunteer_user)
    return _to_task_response(refreshed)


async def upload_task_proof(
    db: AsyncSession,
    *,
    dispatch_id: uuid.UUID,
    file: UploadFile,
    volunteer_user: User,
    base_url: str,
) -> ProofUploadResponse:
    dispatch = await _load_owned_dispatch(db, dispatch_id=dispatch_id, volunteer_user=volunteer_user)
    if dispatch.status not in (
        DispatchRecordStatus.ASSIGNED,
        DispatchRecordStatus.IN_PROGRESS,
        DispatchRecordStatus.DELIVERY_SUBMITTED,
    ):
        raise AppError(
            f"Proof cannot be uploaded for a task in '{dispatch.status.value}' state."
        )

    stored = await save_proof_image(file, dispatch_id=dispatch.id, base_url=base_url)
    return ProofUploadResponse(
        proof_url=stored.proof_url,
        filename=stored.filename,
        content_type=stored.content_type,
        size_bytes=stored.size_bytes,
    )
