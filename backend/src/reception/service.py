# backend/src/reception/service.py
from __future__ import annotations

import csv
import io
import uuid
from datetime import datetime, timezone
from typing import Optional

from fastapi import UploadFile
from sqlalchemy import case, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from backend.src.ai_pipeline.contracts import CrisisType
from backend.src.ai_pipeline.model import AIAssessment, PipelineStatus
from backend.src.applications import service as app_service
from backend.src.applications.model import (
    Application,
    ApplicationStatusLog,
    ObjectionSource,
    SubmissionSource,
    WorkflowStatus,
)
from backend.src.applications.schema import (
    ApplicationDetailResponse,
    ApplicationSummaryResponse,
)
from backend.src.common.exceptions import AppError
from backend.src.common.jobs import ai_worker
from backend.src.dispatches.model import Dispatch, DispatchRecordStatus
from backend.src.notifications import service as notification_service
from backend.src.notifications.model import NotificationEvent
from backend.src.reception.schema import (
    ApproveApplicationRequest,
    AssignVolunteerRequest,
    BulkUploadErrorItem,
    BulkUploadResponse,
    BulkUploadTicketItem,
    CompleteApplicationRequest,
    RaiseObjectionRequest,
    RejectApplicationRequest,
    ReopenTaskRequest,
)
from backend.src.users.model import User
from backend.src.users.schema import normalize_phone
from backend.src.users.service import find_user_by_phone
from backend.src.volunteers.model import Volunteer
from backend.src.volunteers.service import get_volunteer_by_id


async def list_reception_applications(
    db: AsyncSession,
    *,
    submission_source: Optional[SubmissionSource] = None,
    workflow_status: Optional[WorkflowStatus] = None,
    severity_level: Optional[str] = None,
    crisis_type: Optional[str] = None,
    location: Optional[str] = None,
    search: Optional[str] = None,
    sort_by: str = "latest",
    page: int = 1,
    limit: int = 20,
) -> tuple[list[ApplicationSummaryResponse], int]:
    filters = []
    if submission_source:
        filters.append(Application.submission_source == submission_source)
    if workflow_status:
        filters.append(Application.workflow_status == workflow_status)
    if crisis_type:
        filters.append(Application.crisis_type == crisis_type.strip().lower())
    if location:
        loc_term = f"%{location.strip().lower()}%"
        filters.append(
            or_(
                func.lower(func.coalesce(Application.location_normalized, "")).like(loc_term),
                func.lower(func.coalesce(Application.location_raw, "")).like(loc_term),
            )
        )
    if severity_level:
        filters.append(AIAssessment.severity_level == severity_level.strip().upper())
    if search:
        s_term = f"%{search.strip().lower()}%"
        filters.append(
            or_(
                func.lower(Application.ticket_id).like(s_term),
                func.lower(func.coalesce(Application.applicant_name, "")).like(s_term),
                func.coalesce(Application.phone, "").like(f"%{search.strip()}%"),
            )
        )

    count_q = (
        select(func.count(Application.id))
        .outerjoin(AIAssessment, AIAssessment.application_id == Application.id)
        .where(*filters)
    )
    total = int((await db.execute(count_q)).scalar_one() or 0)

    if sort_by == "severity":
        order_clauses = [
            func.coalesce(AIAssessment.severity_score, -1.0).desc(),
            Application.created_at.desc(),
        ]
    elif sort_by == "urgency":
        urgency_rank = case(
            (AIAssessment.time_sensitivity == "IMMEDIATE", 3),
            (AIAssessment.time_sensitivity == "TODAY", 2),
            (AIAssessment.time_sensitivity == "THIS_WEEK", 1),
            else_=0,
        )
        order_clauses = [urgency_rank.desc(), Application.created_at.desc()]
    else:
        order_clauses = [Application.created_at.desc()]

    stmt = (
        select(Application)
        .outerjoin(AIAssessment, AIAssessment.application_id == Application.id)
        .options(
            selectinload(Application.ai_assessment),
            selectinload(Application.dispatches).selectinload(Dispatch.volunteer),
        )
        .where(*filters)
        .order_by(*order_clauses)
        .offset((page - 1) * limit)
        .limit(limit)
    )
    rows = (await db.execute(stmt)).scalars().all()
    return [app_service.to_summary(a) for a in rows], total


async def get_reception_application_detail(
    db: AsyncSession,
    application_id: uuid.UUID,
) -> ApplicationDetailResponse:
    app = await app_service.load_application_with_relations(db, application_id)
    return app_service.to_detail(app, include_traces=True)


async def _assign_volunteer_internal(
    db: AsyncSession,
    *,
    app: Application,
    volunteer: Volunteer,
    assigned_by: User,
    instruction: Optional[str],
    sms_text: Optional[str],
) -> Dispatch:
    now = datetime.now(timezone.utc)

    # Close any existing active dispatch (reassignment support)
    existing_active = (
        await db.execute(
            select(Dispatch).where(Dispatch.active_application_id == app.id)
        )
    ).scalar_one_or_none()
    if existing_active:
        existing_active.status = DispatchRecordStatus.REASSIGNED
        existing_active.active_application_id = None
        if existing_active.volunteer_id != volunteer.id:
            old_vol = (
                await db.execute(select(Volunteer).where(Volunteer.id == existing_active.volunteer_id))
            ).scalar_one_or_none()
            if old_vol and old_vol.active_assignments_count > 0:
                old_vol.active_assignments_count -= 1

    # Flush clearing active_application_id before inserting new active dispatch
    await db.flush()

    default_sms = (
        app.ai_assessment.suggested_sms_draft
        if app.ai_assessment and app.ai_assessment.suggested_sms_draft
        else f"Assalam o Alaikum! Ticket {app.ticket_id} approve ho gaya. Volunteer {volunteer.full_name} rabta karenge."
    )
    default_instruction = (
        instruction
        or (app.ai_assessment.recommended_action_plan if app.ai_assessment else None)
        or f"Assist applicant at {app.location_normalized or app.location_raw or 'provided address'}."
    )

    dispatch = Dispatch(
        application_id=app.id,
        active_application_id=app.id,
        volunteer_id=volunteer.id,
        assigned_by_id=assigned_by.id,
        status=DispatchRecordStatus.ASSIGNED,
        volunteer_instruction=default_instruction,
        sms_sent_text=(sms_text or default_sms)[:300],
        assigned_at=now,
    )
    db.add(dispatch)
    if not existing_active or existing_active.volunteer_id != volunteer.id:
        volunteer.active_assignments_count += 1
    return dispatch


async def approve_application(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    req: ApproveApplicationRequest,
    reviewer: User,
) -> ApplicationDetailResponse:
    app = await app_service.load_application_with_relations(db, application_id)

    if app.workflow_status in (WorkflowStatus.REJECTED, WorkflowStatus.COMPLETED):
        raise AppError(f"Cannot approve an application in '{app.workflow_status.value}' state.")

    prev_status = app.workflow_status
    now = datetime.now(timezone.utc)

    app.reviewed_by_id = reviewer.id
    app.reviewed_at = now
    app.admin_notes = req.admin_notes
    app.objection_reasons = []
    app.objection_source = None

    assigned_volunteer: Optional[Volunteer] = None
    assigned_dispatch: Optional[Dispatch] = None
    if req.volunteer_id is not None:
        assigned_volunteer = await get_volunteer_by_id(db, req.volunteer_id)
        assigned_dispatch = await _assign_volunteer_internal(
            db,
            app=app,
            volunteer=assigned_volunteer,
            assigned_by=reviewer,
            instruction=req.volunteer_instruction,
            sms_text=req.sms_text,
        )
        app.workflow_status = WorkflowStatus.ASSIGNED
        log_note = f"Approved and assigned to volunteer {assigned_volunteer.full_name}."
    else:
        app.workflow_status = WorkflowStatus.APPROVED
        log_note = "Approved by Reception (awaiting volunteer assignment)."

    if req.admin_notes:
        log_note = f"{log_note} Notes: {req.admin_notes}"

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status.value,
            to_status=app.workflow_status.value,
            changed_by_id=reviewer.id,
            note=log_note,
        )
    )
    await db.commit()

    # Send Push Notification to User App
    if assigned_volunteer:
        await notification_service.notify_application_event(
            db,
            user_id=app.applicant_user_id,
            application_id=app.id,
            ticket_id=app.ticket_id,
            event_type=NotificationEvent.VOLUNTEER_ASSIGNED,
            title=f"Application Approved: {app.ticket_id}",
            body=f"Good news! Your application is approved and volunteer {assigned_volunteer.full_name} has been assigned.",
            extra_data={
                "workflow_status": app.workflow_status.value,
                "volunteer_name": assigned_volunteer.full_name,
            },
        )
        if assigned_volunteer.user_id is not None and assigned_dispatch is not None:
            await notification_service.notify_application_event(
                db,
                user_id=assigned_volunteer.user_id,
                application_id=app.id,
                ticket_id=app.ticket_id,
                event_type=NotificationEvent.TASK_ASSIGNED_TO_VOLUNTEER,
                title=f"New Task Assigned: {app.ticket_id}",
                body=f"You have been assigned a {app.crisis_type or 'relief'} case in {app.location_normalized or app.location_raw or 'your area'}.",
                extra_data={
                    "workflow_status": app.workflow_status.value,
                    "dispatch_id": str(assigned_dispatch.id),
                },
            )
    else:
        await notification_service.notify_application_event(
            db,
            user_id=app.applicant_user_id,
            application_id=app.id,
            ticket_id=app.ticket_id,
            event_type=NotificationEvent.APPLICATION_APPROVED,
            title=f"Application Approved: {app.ticket_id}",
            body="Your application has been approved. A volunteer will be assigned shortly.",
            extra_data={"workflow_status": app.workflow_status.value},
        )

    refreshed = await app_service.load_application_with_relations(db, app.id)
    return app_service.to_detail(refreshed, include_traces=True)


async def assign_volunteer(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    req: AssignVolunteerRequest,
    reviewer: User,
) -> ApplicationDetailResponse:
    app = await app_service.load_application_with_relations(db, application_id)

    if app.workflow_status not in (
        WorkflowStatus.APPROVED,
        WorkflowStatus.ASSIGNED,
        WorkflowStatus.PENDING_REVIEW,
    ):
        raise AppError(
            f"Volunteer can only be assigned when status is PENDING_REVIEW, APPROVED, or ASSIGNED (current: {app.workflow_status.value})."
        )

    volunteer = await get_volunteer_by_id(db, req.volunteer_id)
    prev_status = app.workflow_status

    assigned_dispatch = await _assign_volunteer_internal(
        db,
        app=app,
        volunteer=volunteer,
        assigned_by=reviewer,
        instruction=req.volunteer_instruction,
        sms_text=req.sms_text,
    )
    app.workflow_status = WorkflowStatus.ASSIGNED
    if app.reviewed_by_id is None:
        app.reviewed_by_id = reviewer.id
        app.reviewed_at = datetime.now(timezone.utc)

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status.value,
            to_status=WorkflowStatus.ASSIGNED.value,
            changed_by_id=reviewer.id,
            note=f"Volunteer assigned: {volunteer.full_name}",
        )
    )
    await db.commit()

    await notification_service.notify_application_event(
        db,
        user_id=app.applicant_user_id,
        application_id=app.id,
        ticket_id=app.ticket_id,
        event_type=NotificationEvent.VOLUNTEER_ASSIGNED,
        title=f"Volunteer Assigned: {app.ticket_id}",
        body=f"Volunteer {volunteer.full_name} ({volunteer.city}) has been assigned to your case.",
        extra_data={
            "workflow_status": WorkflowStatus.ASSIGNED.value,
            "volunteer_name": volunteer.full_name,
        },
    )
    if volunteer.user_id is not None:
        await notification_service.notify_application_event(
            db,
            user_id=volunteer.user_id,
            application_id=app.id,
            ticket_id=app.ticket_id,
            event_type=NotificationEvent.TASK_ASSIGNED_TO_VOLUNTEER,
            title=f"New Task Assigned: {app.ticket_id}",
            body=f"You have been assigned a {app.crisis_type or 'relief'} case in {app.location_normalized or app.location_raw or 'your area'}.",
            extra_data={
                "workflow_status": WorkflowStatus.ASSIGNED.value,
                "dispatch_id": str(assigned_dispatch.id),
            },
        )

    refreshed = await app_service.load_application_with_relations(db, app.id)
    return app_service.to_detail(refreshed, include_traces=True)


async def raise_objection(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    req: RaiseObjectionRequest,
    reviewer: User,
) -> ApplicationDetailResponse:
    app = await app_service.load_application_with_relations(db, application_id)
    if app.workflow_status in (WorkflowStatus.COMPLETED, WorkflowStatus.REJECTED):
        raise AppError(f"Cannot raise objection on '{app.workflow_status.value}' application.")

    prev_status = app.workflow_status
    now = datetime.now(timezone.utc)
    clean_reasons = [r.strip() for r in req.reasons if r.strip()]
    if not clean_reasons:
        raise AppError("At least one non-empty objection reason is required.")

    app.workflow_status = WorkflowStatus.OBJECTION_RAISED
    app.objection_source = ObjectionSource.RECEPTION
    app.objection_reasons = clean_reasons
    app.objection_raised_at = now
    app.reviewed_by_id = reviewer.id
    app.reviewed_at = now
    if req.admin_notes:
        app.admin_notes = req.admin_notes

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status.value,
            to_status=WorkflowStatus.OBJECTION_RAISED.value,
            changed_by_id=reviewer.id,
            note="Reception raised objection: " + "; ".join(clean_reasons),
        )
    )
    await db.commit()

    await notification_service.notify_application_event(
        db,
        user_id=app.applicant_user_id,
        application_id=app.id,
        ticket_id=app.ticket_id,
        event_type=NotificationEvent.OBJECTION_RAISED,
        title=f"Action Required: {app.ticket_id}",
        body=f"Reception requested updates: {'; '.join(clean_reasons[:2])}",
        extra_data={
            "workflow_status": WorkflowStatus.OBJECTION_RAISED.value,
            "objection_reasons": "; ".join(clean_reasons[:3]),
        },
    )

    refreshed = await app_service.load_application_with_relations(db, app.id)
    return app_service.to_detail(refreshed, include_traces=True)


async def reject_application(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    req: RejectApplicationRequest,
    reviewer: User,
) -> ApplicationDetailResponse:
    app = await app_service.load_application_with_relations(db, application_id)
    if app.workflow_status == WorkflowStatus.COMPLETED:
        raise AppError("Cannot reject a completed application.")

    prev_status = app.workflow_status
    now = datetime.now(timezone.utc)

    # Release any active dispatch
    active_d = (
        await db.execute(select(Dispatch).where(Dispatch.active_application_id == app.id))
    ).scalar_one_or_none()
    if active_d:
        active_d.status = DispatchRecordStatus.CANCELLED
        active_d.active_application_id = None
        vol = (
            await db.execute(select(Volunteer).where(Volunteer.id == active_d.volunteer_id))
        ).scalar_one_or_none()
        if vol and vol.active_assignments_count > 0:
            vol.active_assignments_count -= 1

    app.workflow_status = WorkflowStatus.REJECTED
    app.rejection_reason = req.reason.strip()
    app.reviewed_by_id = reviewer.id
    app.reviewed_at = now
    if req.admin_notes:
        app.admin_notes = req.admin_notes

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status.value,
            to_status=WorkflowStatus.REJECTED.value,
            changed_by_id=reviewer.id,
            note=f"Rejected: {app.rejection_reason}",
        )
    )
    await db.commit()

    await notification_service.notify_application_event(
        db,
        user_id=app.applicant_user_id,
        application_id=app.id,
        ticket_id=app.ticket_id,
        event_type=NotificationEvent.APPLICATION_REJECTED,
        title=f"Application Update: {app.ticket_id}",
        body=f"Your application could not be approved: {app.rejection_reason}",
        extra_data={
            "workflow_status": WorkflowStatus.REJECTED.value,
            "rejection_reason": app.rejection_reason or "",
        },
    )

    refreshed = await app_service.load_application_with_relations(db, app.id)
    return app_service.to_detail(refreshed, include_traces=True)


async def complete_application(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    req: CompleteApplicationRequest,
    reviewer: User,
) -> ApplicationDetailResponse:
    app = await app_service.load_application_with_relations(db, application_id)
    if app.workflow_status not in (
        WorkflowStatus.APPROVED,
        WorkflowStatus.ASSIGNED,
        WorkflowStatus.IN_PROGRESS,
        WorkflowStatus.DELIVERY_SUBMITTED,
    ):
        raise AppError(
            f"Only APPROVED, ASSIGNED, IN_PROGRESS, or DELIVERY_SUBMITTED applications can be completed (current: {app.workflow_status.value})."
        )

    prev_status = app.workflow_status
    now = datetime.now(timezone.utc)

    active_d = (
        await db.execute(select(Dispatch).where(Dispatch.active_application_id == app.id))
    ).scalar_one_or_none()
    if active_d:
        active_d.status = DispatchRecordStatus.COMPLETED
        active_d.active_application_id = None
        active_d.verification_note = req.completion_note
        active_d.completed_at = now
        vol = (
            await db.execute(select(Volunteer).where(Volunteer.id == active_d.volunteer_id))
        ).scalar_one_or_none()
        if vol and vol.active_assignments_count > 0:
            vol.active_assignments_count -= 1

    app.workflow_status = WorkflowStatus.COMPLETED
    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status.value,
            to_status=WorkflowStatus.COMPLETED.value,
            changed_by_id=reviewer.id,
            note=req.completion_note or "Delivery verified and case marked as completed.",
        )
    )
    await db.commit()

    await notification_service.notify_application_event(
        db,
        user_id=app.applicant_user_id,
        application_id=app.id,
        ticket_id=app.ticket_id,
        event_type=NotificationEvent.CASE_COMPLETED,
        title=f"Case Completed: {app.ticket_id}",
        body="Your assistance case has been marked as completed. Thank you for using RaahAI.",
        extra_data={"workflow_status": WorkflowStatus.COMPLETED.value},
    )

    refreshed = await app_service.load_application_with_relations(db, app.id)
    return app_service.to_detail(refreshed, include_traces=True)


async def reopen_delivery_task(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    req: ReopenTaskRequest,
    reviewer: User,
) -> ApplicationDetailResponse:
    app = await app_service.load_application_with_relations(db, application_id)
    if app.workflow_status != WorkflowStatus.DELIVERY_SUBMITTED:
        raise AppError(
            f"Only DELIVERY_SUBMITTED applications can be reopened (current: {app.workflow_status.value})."
        )

    active_d = (
        await db.execute(select(Dispatch).where(Dispatch.active_application_id == app.id))
    ).scalar_one_or_none()
    if not active_d:
        raise AppError("No active dispatch found to reopen.")

    active_d.status = DispatchRecordStatus.IN_PROGRESS
    active_d.verification_note = req.reason.strip()
    app.workflow_status = WorkflowStatus.IN_PROGRESS

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=WorkflowStatus.DELIVERY_SUBMITTED.value,
            to_status=WorkflowStatus.IN_PROGRESS.value,
            changed_by_id=reviewer.id,
            note=f"Reception reopened task after delivery review: {active_d.verification_note}",
        )
    )
    await db.commit()

    vol = (
        await db.execute(select(Volunteer).where(Volunteer.id == active_d.volunteer_id))
    ).scalar_one_or_none()
    if vol and vol.user_id is not None:
        await notification_service.notify_application_event(
            db,
            user_id=vol.user_id,
            application_id=app.id,
            ticket_id=app.ticket_id,
            event_type=NotificationEvent.TASK_REOPENED_FOR_VOLUNTEER,
            title=f"Task Reopened: {app.ticket_id}",
            body=f"Reception requested follow-up: {active_d.verification_note}",
            extra_data={
                "workflow_status": WorkflowStatus.IN_PROGRESS.value,
                "dispatch_id": str(active_d.id),
                "reopen_reason": active_d.verification_note or "",
            },
        )

    refreshed = await app_service.load_application_with_relations(db, app.id)
    return app_service.to_detail(refreshed, include_traces=True)


async def requeue_ai_processing(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    reviewer: User,
) -> dict:
    app = await app_service.load_application_with_relations(db, application_id)
    prev_status = app.workflow_status
    now = datetime.now(timezone.utc)

    app.workflow_status = WorkflowStatus.AI_PROCESSING
    if app.ai_assessment:
        app.ai_assessment.pipeline_status = PipelineStatus.QUEUED
        app.ai_assessment.pipeline_stage = "manual_requeue"
        app.ai_assessment.queued_at = now
    else:
        db.add(
            AIAssessment(
                application_id=app.id,
                pipeline_status=PipelineStatus.QUEUED,
                pipeline_stage="manual_requeue",
                queued_at=now,
            )
        )

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=prev_status.value,
            to_status=WorkflowStatus.AI_PROCESSING.value,
            changed_by_id=reviewer.id,
            note="Manually re-queued for AI processing by Reception.",
        )
    )
    await db.commit()
    ai_worker.notify_new_job()
    return {
        "success": True,
        "application_id": str(app.id),
        "ticket_id": app.ticket_id,
        "workflow_status": app.workflow_status.value,
    }


MAX_BULK_FILE_BYTES = 5 * 1024 * 1024
MAX_BULK_ROWS = 1000


def _pick_col(row_map: dict[str, str], *keys: str) -> str:
    for k in keys:
        if k in row_map and row_map[k].strip():
            return row_map[k].strip()
    return ""


async def bulk_upload_applications(
    db: AsyncSession,
    *,
    file: UploadFile,
    reviewer: User,
) -> BulkUploadResponse:
    content = await file.read()
    if not content:
        raise AppError("Uploaded spreadsheet is empty.")
    if len(content) > MAX_BULK_FILE_BYTES:
        raise AppError("Spreadsheet exceeds maximum allowed size of 5MB.")

    filename = (file.filename or "").lower()
    raw_rows: list[tuple[int, dict[str, str]]] = []

    if filename.endswith(".csv"):
        text = content.decode("utf-8-sig", errors="ignore")
        reader = csv.DictReader(io.StringIO(text))
        for row_idx, row in enumerate(reader, start=2):
            norm_map = {
                str(k).strip().lower(): (str(v).strip() if v is not None else "")
                for k, v in row.items()
                if k is not None
            }
            if any(norm_map.values()):
                raw_rows.append((row_idx, norm_map))
    elif filename.endswith(".xlsx"):
        import openpyxl

        wb = openpyxl.load_workbook(io.BytesIO(content), data_only=True)
        sheet = wb.active
        header_row = next(sheet.iter_rows(min_row=1, max_row=1, values_only=True), None)
        if not header_row:
            raise AppError("Excel file has no header row.")
        headers = [str(h).strip().lower() if h is not None else f"col_{i}" for i, h in enumerate(header_row)]
        for row_idx, values in enumerate(sheet.iter_rows(min_row=2, values_only=True), start=2):
            norm_map = {
                headers[i]: (str(values[i]).strip() if i < len(values) and values[i] is not None else "")
                for i in range(len(headers))
            }
            if any(norm_map.values()):
                raw_rows.append((row_idx, norm_map))
    else:
        raise AppError("Only .csv and .xlsx files are supported.")

    if not raw_rows:
        raise AppError("Spreadsheet contains no data rows.")
    if len(raw_rows) > MAX_BULK_ROWS:
        raise AppError(f"Spreadsheet exceeds maximum limit of {MAX_BULK_ROWS} rows (found {len(raw_rows)}).")

    created_tickets: list[BulkUploadTicketItem] = []
    errors: list[BulkUploadErrorItem] = []

    for row_num, row_map in raw_rows:
        raw_phone = _pick_col(row_map, "phone", "mobile", "contact")
        location = _pick_col(row_map, "location", "city", "location_text", "address")
        description = _pick_col(row_map, "description", "notes", "details")
        applicant_name = _pick_col(row_map, "applicant_name", "name") or None
        crisis_raw = _pick_col(row_map, "crisis_type", "crisis").lower()
        fam_raw = _pick_col(row_map, "family_size")
        inc_raw = _pick_col(row_map, "income_monthly", "income")

        clean_phone = normalize_phone(raw_phone)
        if not clean_phone or sum(ch.isdigit() for ch in clean_phone) < 10:
            errors.append(BulkUploadErrorItem(row=row_num, reason=f"Invalid or missing phone '{raw_phone}'."))
            continue
        if not location:
            errors.append(BulkUploadErrorItem(row=row_num, reason="Missing location/city."))
            continue
        if not description:
            errors.append(BulkUploadErrorItem(row=row_num, reason="Missing description/notes."))
            continue

        crisis_val: Optional[str] = None
        if crisis_raw:
            try:
                crisis_val = CrisisType(crisis_raw).value
            except ValueError:
                errors.append(BulkUploadErrorItem(row=row_num, reason=f"Invalid crisis_type '{crisis_raw}'."))
                continue

        family_size = 1
        if fam_raw:
            try:
                family_size = max(1, min(30, int(float(fam_raw))))
            except ValueError:
                errors.append(BulkUploadErrorItem(row=row_num, reason=f"Invalid family_size '{fam_raw}'."))
                continue

        income_monthly = 0
        if inc_raw:
            try:
                income_monthly = max(0, int(float(inc_raw)))
            except ValueError:
                errors.append(BulkUploadErrorItem(row=row_num, reason=f"Invalid income_monthly '{inc_raw}'."))
                continue

        matched_user = await find_user_by_phone(db, clean_phone)
        raw_lines = [
            f"Name: {applicant_name}" if applicant_name else None,
            f"Phone: {clean_phone}",
            f"Location: {location}",
            f"Crisis Type: {crisis_val}" if crisis_val else None,
            f"Family Size: {family_size}",
            f"Monthly Income: {income_monthly}",
            f"Details: {description}",
        ]
        raw_input = "\n".join(line for line in raw_lines if line)
        ticket_id = app_service.generate_ticket_id()

        app = Application(
            ticket_id=ticket_id,
            applicant_user_id=matched_user.id if matched_user else None,
            submitted_by_user_id=reviewer.id,
            submission_source=SubmissionSource.RECEPTION,
            raw_input=raw_input,
            dedup_hash=app_service.compute_dedup_hash(clean_phone, crisis_val, raw_input),
            applicant_name=applicant_name,
            phone=clean_phone,
            location_raw=location,
            crisis_type=crisis_val,
            family_size=family_size,
            income_monthly=income_monthly,
            description_original=description,
            description_en="",
            workflow_status=WorkflowStatus.SUBMITTED,
        )
        db.add(app)
        await db.flush()

        db.add(
            AIAssessment(
                application_id=app.id,
                pipeline_status=PipelineStatus.QUEUED,
                pipeline_stage="bulk_queued",
            )
        )
        db.add(
            ApplicationStatusLog(
                application_id=app.id,
                from_status=None,
                to_status=WorkflowStatus.SUBMITTED.value,
                changed_by_id=reviewer.id,
                note="Imported via Reception bulk spreadsheet upload.",
            )
        )
        created_tickets.append(
            BulkUploadTicketItem(
                row=row_num,
                application_id=app.id,
                ticket_id=ticket_id,
                applicant_name=applicant_name,
            )
        )

    if created_tickets:
        await db.commit()
        ai_worker.notify_new_job()

    return BulkUploadResponse(
        total_rows=len(raw_rows),
        imported_count=len(created_tickets),
        failed_count=len(errors),
        created_tickets=created_tickets,
        errors=errors,
    )
