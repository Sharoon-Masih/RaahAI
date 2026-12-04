# backend/src/applications/service.py
from __future__ import annotations

import hashlib
import uuid
from datetime import datetime, timedelta, timezone
from typing import Optional

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from backend.src.ai_pipeline.model import AIAssessment, PipelineStatus
from backend.src.applications.model import (
    Application,
    ApplicationStatusLog,
    SubmissionSource,
    WorkflowStatus,
)
from backend.src.applications.schema import (
    ApplicationDetailResponse,
    ApplicationSummaryResponse,
    PublicSubmitApplicationRequest,
    PublicSubmitResponse,
    ResubmitApplicationRequest,
    StatusLogResponse,
    SubmitApplicationRequest,
    SubmitApplicationResponse,
)
from backend.src.common.exceptions import AppError, ForbiddenError, NotFoundError
from backend.src.common.jobs import ai_worker
from backend.src.dispatches.model import Dispatch, DispatchRecordStatus
from backend.src.dispatches.schema import DispatchResponse
from backend.src.users.model import User
from backend.src.users.schema import normalize_phone
from backend.src.users.service import find_user_by_phone, get_or_create_guest_applicant
from backend.src.volunteers.schema import VolunteerResponse


def generate_ticket_id() -> str:
    date_part = datetime.now(timezone.utc).strftime("%Y%m%d")
    short = uuid.uuid4().hex[:6].upper()
    return f"RAAH-{date_part}-{short}"


def compute_dedup_hash(phone: Optional[str], crisis_type: Optional[str], text: str) -> str:
    digits = "".join(ch for ch in (phone or "") if ch.isdigit())[-10:]
    crisis = (crisis_type or "").strip().lower()
    snippet = text.strip().lower()[:200]
    return hashlib.sha256(f"{digits}:{crisis}:{snippet}".encode("utf-8")).hexdigest()


def build_raw_input_from_request(req: SubmitApplicationRequest) -> tuple[str, str]:
    """Return (raw_input_for_ai, description_original)."""
    if req.raw_input and req.raw_input.strip() and not (
        req.applicant_name or req.location_text or req.crisis_type or req.description
    ):
        raw = req.raw_input.strip()
        return raw, raw

    parts = []
    if req.applicant_name:
        parts.append(f"Name: {req.applicant_name.strip()}")
    if req.phone:
        parts.append(f"Phone: {req.phone.strip()}")
    if req.location_text:
        parts.append(f"Location: {req.location_text.strip()}")
    if req.crisis_type:
        parts.append(f"Crisis Type: {req.crisis_type.value}")
    if req.family_size is not None:
        parts.append(f"Family Size: {req.family_size}")
    if req.income_monthly is not None:
        parts.append(f"Monthly Income: {req.income_monthly}")
    if req.description and req.description.strip():
        parts.append(f"Details: {req.description.strip()}")
    if req.raw_input and req.raw_input.strip():
        parts.append(f"Additional Text: {req.raw_input.strip()}")

    combined = "\n".join(parts)
    desc_orig = (req.description or req.raw_input or combined).strip()
    return combined, desc_orig


def _active_dispatch_from_app(app: Application) -> Optional[Dispatch]:
    for d in app.dispatches or []:
        if d.status in (
            DispatchRecordStatus.ASSIGNED,
            DispatchRecordStatus.IN_PROGRESS,
            DispatchRecordStatus.DELIVERY_SUBMITTED,
        ):
            return d
    return None


def to_summary(app: Application) -> ApplicationSummaryResponse:
    active_d = _active_dispatch_from_app(app)
    vol_name = active_d.volunteer.full_name if active_d and active_d.volunteer else None
    assessment = app.ai_assessment

    return ApplicationSummaryResponse(
        id=app.id,
        ticket_id=app.ticket_id,
        submission_source=app.submission_source,
        workflow_status=app.workflow_status,
        applicant_name=app.applicant_name,
        phone=app.phone,
        location_normalized=app.location_normalized or app.location_raw,
        crisis_type=app.crisis_type,
        family_size=app.family_size,
        income_monthly=app.income_monthly,
        objection_source=app.objection_source,
        objection_reasons=list(app.objection_reasons or []),
        resubmission_count=app.resubmission_count,
        severity_score=assessment.severity_score if assessment else None,
        severity_level=assessment.severity_level if assessment else None,
        time_sensitivity=assessment.time_sensitivity if assessment else None,
        assigned_volunteer_name=vol_name,
        created_at=app.created_at,
        updated_at=app.updated_at,
    )


def to_detail(app: Application, include_traces: bool = True) -> ApplicationDetailResponse:
    active_d = _active_dispatch_from_app(app)
    active_dispatch_resp = None
    if active_d:
        active_dispatch_resp = DispatchResponse(
            id=active_d.id,
            application_id=active_d.application_id,
            volunteer_id=active_d.volunteer_id,
            assigned_by_id=active_d.assigned_by_id,
            status=active_d.status,
            volunteer_instruction=active_d.volunteer_instruction,
            sms_sent_text=active_d.sms_sent_text,
            assigned_at=active_d.assigned_at,
            started_at=active_d.started_at,
            delivery_submitted_at=active_d.delivery_submitted_at,
            delivery_note=active_d.delivery_note,
            proof_url=active_d.proof_url,
            verification_note=active_d.verification_note,
            completed_at=active_d.completed_at,
            volunteer=VolunteerResponse.model_validate(active_d.volunteer) if active_d.volunteer else None,
        )

    summary = to_summary(app)
    return ApplicationDetailResponse(
        **summary.model_dump(),
        applicant_user_id=app.applicant_user_id,
        submitted_by_user_id=app.submitted_by_user_id,
        raw_input=app.raw_input,
        location_raw=app.location_raw,
        has_children=app.has_children,
        medical_emergency=app.medical_emergency,
        language_detected=app.language_detected,
        description_original=app.description_original,
        description_en=app.description_en,
        objection_raised_at=app.objection_raised_at,
        last_resubmitted_at=app.last_resubmitted_at,
        reviewed_by_id=app.reviewed_by_id,
        reviewed_at=app.reviewed_at,
        admin_notes=app.admin_notes,
        rejection_reason=app.rejection_reason,
        ai_assessment=app.ai_assessment,
        active_dispatch=active_dispatch_resp,
        status_logs=[StatusLogResponse.model_validate(l) for l in (app.status_logs or [])],
        agent_traces=list(app.agent_traces or []) if include_traces else [],
    )


async def submit_application(
    db: AsyncSession,
    *,
    req: SubmitApplicationRequest,
    submitted_by: User,
    source: SubmissionSource,
) -> SubmitApplicationResponse:
    raw_input, desc_orig = build_raw_input_from_request(req)
    clean_phone = normalize_phone(req.phone) or (submitted_by.phone if source == SubmissionSource.USER_APP else None)
    crisis_val = req.crisis_type.value if req.crisis_type else None

    dedup_hash = compute_dedup_hash(clean_phone, crisis_val, raw_input)
    cutoff = datetime.now(timezone.utc) - timedelta(minutes=10)

    # Deduplication within 10-minute window
    dup_q = (
        select(Application)
        .where(
            Application.dedup_hash == dedup_hash,
            Application.created_at >= cutoff,
            Application.workflow_status != WorkflowStatus.AI_FAILED,
        )
        .order_by(Application.created_at.desc())
        .limit(1)
    )
    if source == SubmissionSource.USER_APP:
        dup_q = dup_q.where(Application.applicant_user_id == submitted_by.id)

    existing_dup = (await db.execute(dup_q)).scalar_one_or_none()
    if existing_dup:
        return SubmitApplicationResponse(
            message="Duplicate submission detected within 10 minutes; returning existing ticket.",
            application_id=existing_dup.id,
            ticket_id=existing_dup.ticket_id,
            workflow_status=existing_dup.workflow_status,
            is_duplicate=True,
        )

    # Link applicant_user_id
    applicant_user_id: Optional[uuid.UUID] = None
    if source == SubmissionSource.USER_APP:
        applicant_user_id = submitted_by.id
    elif clean_phone:
        matched_user = await find_user_by_phone(db, clean_phone)
        if matched_user:
            applicant_user_id = matched_user.id

    ticket_id = generate_ticket_id()
    app = Application(
        ticket_id=ticket_id,
        applicant_user_id=applicant_user_id,
        submitted_by_user_id=submitted_by.id,
        submission_source=source,
        raw_input=raw_input,
        dedup_hash=dedup_hash,
        applicant_name=(req.applicant_name.strip() if req.applicant_name else (submitted_by.full_name if source == SubmissionSource.USER_APP else None)),
        phone=clean_phone,
        location_raw=req.location_text.strip() if req.location_text else None,
        crisis_type=crisis_val,
        family_size=req.family_size or 1,
        income_monthly=req.income_monthly or 0,
        description_original=desc_orig,
        description_en="",
        workflow_status=WorkflowStatus.SUBMITTED,
    )
    db.add(app)
    await db.flush()

    db.add(
        AIAssessment(
            application_id=app.id,
            pipeline_status=PipelineStatus.QUEUED,
            pipeline_stage="queued",
        )
    )
    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=None,
            to_status=WorkflowStatus.SUBMITTED.value,
            changed_by_id=submitted_by.id,
            note=f"Submitted via {source.value}",
        )
    )
    await db.commit()
    await db.refresh(app)

    ai_worker.notify_new_job()

    return SubmitApplicationResponse(
        message="Application submitted and queued for AI processing.",
        application_id=app.id,
        ticket_id=app.ticket_id,
        workflow_status=app.workflow_status,
        is_duplicate=False,
    )


async def submit_public_application(
    db: AsyncSession,
    *,
    req: PublicSubmitApplicationRequest,
) -> PublicSubmitResponse:
    guest_or_existing = await get_or_create_guest_applicant(
        db,
        full_name=req.applicant_name,
        phone=req.phone,
        city=req.location_text,
    )
    submit_req = SubmitApplicationRequest(
        raw_input=req.raw_input,
        applicant_name=req.applicant_name,
        phone=req.phone,
        location_text=req.location_text,
        crisis_type=req.crisis_type,
        family_size=req.family_size,
        income_monthly=req.income_monthly,
        description=req.description,
    )
    res = await submit_application(
        db,
        req=submit_req,
        submitted_by=guest_or_existing,
        source=SubmissionSource.USER_APP,
    )
    return PublicSubmitResponse(
        success=True,
        application_id=res.application_id,
        ticket_id=res.ticket_id,
        workflow_status=res.workflow_status,
        message=f"Aap ki darkhwast darj kar li gayi hai. Ticket ID mehfooz rakhein: {res.ticket_id}",
    )


async def list_my_applications(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    workflow_status: Optional[WorkflowStatus] = None,
    crisis_type: Optional[str] = None,
    page: int = 1,
    limit: int = 20,
) -> tuple[list[ApplicationSummaryResponse], int]:
    filters = [Application.applicant_user_id == user_id]
    if workflow_status:
        filters.append(Application.workflow_status == workflow_status)
    if crisis_type:
        filters.append(Application.crisis_type == crisis_type.strip().lower())

    total = int(
        (await db.execute(select(func.count(Application.id)).where(*filters))).scalar_one() or 0
    )
    rows = (
        await db.execute(
            select(Application)
            .options(
                selectinload(Application.ai_assessment),
                selectinload(Application.dispatches).selectinload(Dispatch.volunteer),
            )
            .where(*filters)
            .order_by(Application.created_at.desc())
            .offset((page - 1) * limit)
            .limit(limit)
        )
    ).scalars().all()

    return [to_summary(a) for a in rows], total


async def load_application_with_relations(
    db: AsyncSession,
    application_id: uuid.UUID,
) -> Application:
    stmt = (
        select(Application)
        .options(
            selectinload(Application.ai_assessment),
            selectinload(Application.agent_traces),
            selectinload(Application.status_logs),
            selectinload(Application.dispatches).selectinload(Dispatch.volunteer),
        )
        .where(Application.id == application_id)
        .execution_options(populate_existing=True)
    )
    app = (await db.execute(stmt)).scalar_one_or_none()
    if not app:
        raise NotFoundError(f"Application '{application_id}' not found.")
    return app


async def get_my_application_detail(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    current_user: User,
) -> ApplicationDetailResponse:
    app = await load_application_with_relations(db, application_id)
    if app.applicant_user_id != current_user.id:
        raise ForbiddenError("You can only view your own applications.")
    return to_detail(app, include_traces=False)


async def resubmit_application(
    db: AsyncSession,
    *,
    application_id: uuid.UUID,
    req: ResubmitApplicationRequest,
    actor: User,
    is_reception: bool = False,
) -> SubmitApplicationResponse:
    app = await load_application_with_relations(db, application_id)

    if not is_reception and app.applicant_user_id != actor.id:
        raise ForbiddenError("You can only resubmit your own applications.")

    if app.workflow_status != WorkflowStatus.OBJECTION_RAISED:
        raise AppError(
            f"Only applications with status OBJECTION_RAISED can be resubmitted (current: {app.workflow_status.value})."
        )

    if req.applicant_name is not None:
        app.applicant_name = req.applicant_name.strip() or app.applicant_name
    if req.phone is not None:
        app.phone = normalize_phone(req.phone) or app.phone
    if req.location_text is not None:
        app.location_raw = req.location_text.strip() or app.location_raw
        app.location_normalized = None  # Let AI re-normalize updated location
    if req.crisis_type is not None:
        app.crisis_type = req.crisis_type.value
    if req.family_size is not None:
        app.family_size = req.family_size
    if req.income_monthly is not None:
        app.income_monthly = req.income_monthly

    # Merge updated context into raw_input for fresh AI pass
    extra_lines = []
    if req.applicant_name:
        extra_lines.append(f"Name: {app.applicant_name}")
    if req.phone:
        extra_lines.append(f"Phone: {app.phone}")
    if req.location_text:
        extra_lines.append(f"Location: {app.location_raw}")
    if req.crisis_type:
        extra_lines.append(f"Crisis Type: {app.crisis_type}")
    if req.family_size is not None:
        extra_lines.append(f"Family Size: {app.family_size}")
    if req.income_monthly is not None:
        extra_lines.append(f"Monthly Income: {app.income_monthly}")
    if req.description and req.description.strip():
        app.description_original = req.description.strip()
        extra_lines.append(f"Updated Details: {app.description_original}")
    if req.clarification_note and req.clarification_note.strip():
        extra_lines.append(f"Applicant Clarification: {req.clarification_note.strip()}")

    if req.raw_input and req.raw_input.strip():
        app.raw_input = req.raw_input.strip()
        app.description_original = app.raw_input
    elif extra_lines:
        app.raw_input = (
            f"{app.description_original}\n\n[Resubmission Update #{app.resubmission_count + 1}]\n"
            + "\n".join(extra_lines)
        )

    now = datetime.now(timezone.utc)
    app.resubmission_count += 1
    app.last_resubmitted_at = now
    app.objection_reasons = []
    app.workflow_status = WorkflowStatus.AI_PROCESSING

    if app.ai_assessment:
        app.ai_assessment.pipeline_status = PipelineStatus.QUEUED
        app.ai_assessment.pipeline_stage = "resubmitted_queued"
        app.ai_assessment.queued_at = now
    else:
        db.add(
            AIAssessment(
                application_id=app.id,
                pipeline_status=PipelineStatus.QUEUED,
                pipeline_stage="resubmitted_queued",
                queued_at=now,
            )
        )

    db.add(
        ApplicationStatusLog(
            application_id=app.id,
            from_status=WorkflowStatus.OBJECTION_RAISED.value,
            to_status=WorkflowStatus.AI_PROCESSING.value,
            changed_by_id=actor.id,
            note=f"Resubmission #{app.resubmission_count} queued for AI re-evaluation.",
        )
    )

    await db.commit()
    ai_worker.notify_new_job()

    return SubmitApplicationResponse(
        message="Application updated and re-queued for AI review.",
        application_id=app.id,
        ticket_id=app.ticket_id,
        workflow_status=app.workflow_status,
    )
