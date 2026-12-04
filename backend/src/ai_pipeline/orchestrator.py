# backend/src/ai_pipeline/orchestrator.py
# ============================================================
# Full 5-Agent Sequential AI Orchestrator (runs inside AIWorker).
# Reads Application from RDBMS, executes Intake -> Validation ->
# SeverityImpact -> Action -> DispatchRecommendation, saves
# AIAssessment + AgentTraces, and triggers OBJECTION_RAISED push
# notification if AI finds the application incomplete.
# ============================================================

from __future__ import annotations

import asyncio
import logging
import time
import uuid
from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.ai_pipeline.gemini_client import (
    get_case_gemini_calls,
    reset_case_gemini_calls,
)
from backend.src.ai_pipeline.model import AgentTrace, AIAssessment, PipelineStatus
from backend.src.applications.model import (
    Application,
    ApplicationStatusLog,
    ObjectionSource,
    WorkflowStatus,
)
from backend.src.common.config import settings
from backend.src.notifications import service as notification_service
from backend.src.notifications.model import NotificationEvent
from backend.src.volunteers.model import Volunteer
from backend.src.ai_pipeline.contracts import (
    CaseObject,
    DispatchStatus,
    TraceObject,
    ValidationStatus,
)

logger = logging.getLogger(__name__)


async def _run_stage_with_timeout(
    stage_name: str,
    coro,
    case: Optional[CaseObject] = None,
    raw_input: str = "",
    submission_source: str = "USER_APP",
    ticket_id: str = "",
) -> CaseObject:
    timeout_sec = settings.PIPELINE_STAGE_TIMEOUT_SEC
    t0 = time.perf_counter()
    try:
        result = await asyncio.wait_for(coro, timeout=timeout_sec)
        elapsed = time.perf_counter() - t0
        logger.info("[Orchestrator] %s finished in %.2fs", stage_name, elapsed)
        return result
    except asyncio.TimeoutError:
        err_msg = f"{stage_name} timed out after {timeout_sec}s"
        logger.error("[Orchestrator] %s", err_msg)
    except Exception as exc:
        err_msg = f"{stage_name} exception: {exc}"
        logger.exception("[Orchestrator] %s", err_msg)

    if case is not None:
        case.stage_errors.append(err_msg)
        case.pipeline_stage = f"{stage_name.lower()}_error"
        if stage_name == "ValidationAgent":
            case.validation_status = ValidationStatus.NEED_MORE_INFO
            case.validation_reasons.append("Validation timed out or failed — flagged for review.")
        elif stage_name == "SeverityImpactAgent":
            case.key_insight = "Severity scoring failed — manual triage recommended."
        elif stage_name == "ActionAgent":
            case.action_plan = "Manual review required: Action generation failed."

        case.append_trace(
            TraceObject(
                agent=stage_name,
                timestamp=datetime.now(timezone.utc).isoformat(),
                action="STAGE_FALLBACK",
                reasoning=err_msg,
                tool_calls=[],
                output_summary=f"{stage_name} fallback applied.",
            )
        )
        return case

    emergency = CaseObject(
        case_id=str(uuid.uuid4()),
        ticket_id=ticket_id or None,
        description_original=raw_input,
        submission_source=submission_source,
        dispatch_status=DispatchStatus.PENDING_MANUAL,
        pipeline_stage="INTAKE_FAILED",
        stage_errors=[err_msg],
    )
    emergency.append_trace(
        TraceObject(
            agent=stage_name,
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="INTAKE_ERROR",
            reasoning=err_msg,
            tool_calls=[],
            output_summary="Intake failed; raw input preserved.",
        )
    )
    return emergency


async def run_orchestrator_for_application(db: AsyncSession, application_id: uuid.UUID) -> None:
    """Execute the full 5-agent sequential pipeline for one queued application."""
    from backend.src.ai_pipeline.agents.action.agent import run as run_action
    from backend.src.ai_pipeline.agents.dispatch.agent import run as run_dispatch_recommendation
    from backend.src.ai_pipeline.agents.intake.agent import run as run_intake
    from backend.src.ai_pipeline.agents.severity_impact.agent import run as run_severity_impact
    from backend.src.ai_pipeline.agents.validation.agent import run as run_validation

    app = (
        await db.execute(select(Application).where(Application.id == application_id))
    ).scalar_one_or_none()
    if not app:
        logger.warning("[Orchestrator] Application %s not found.", application_id)
        return

    assessment = (
        await db.execute(select(AIAssessment).where(AIAssessment.application_id == application_id))
    ).scalar_one_or_none()
    if not assessment:
        assessment = AIAssessment(application_id=application_id)
        db.add(assessment)

    prev_workflow_status = app.workflow_status
    was_reception_objection = app.objection_source == ObjectionSource.RECEPTION
    run_number = app.resubmission_count + 1

    reset_case_gemini_calls()

    # Load available volunteers from RDBMS for Stage 5 recommendation
    avail_vols = (
        await db.execute(
            select(Volunteer)
            .where(Volunteer.is_available.is_(True))
            .order_by(Volunteer.active_assignments_count.asc())
        )
    ).scalars().all()
    volunteer_dicts = [
        {
            "id": str(v.id),
            "full_name": v.full_name,
            "city": v.city,
            "area": v.area or "",
            "skills": v.skills or [],
        }
        for v in avail_vols
    ]

    try:
        # Stage 1: Intake
        case = await _run_stage_with_timeout(
            "IntakeAgent",
            run_intake(app.raw_input, app.submission_source.value),
            raw_input=app.raw_input,
            submission_source=app.submission_source.value,
            ticket_id=app.ticket_id,
        )
        case.case_id = str(app.id)
        case.ticket_id = app.ticket_id

        # Preserve explicit structured form values if Intake returned None
        if not case.applicant_name and app.applicant_name:
            case.applicant_name = app.applicant_name
        if not case.phone and app.phone:
            case.phone = app.phone
        if not case.location_normalized and app.location_raw:
            case.location_normalized = app.location_raw
        if not case.crisis_type and app.crisis_type:
            case.crisis_type = app.crisis_type
        if app.family_size and app.family_size > 1 and case.family_size == 1:
            case.family_size = app.family_size
        if app.income_monthly and app.income_monthly > 0 and case.income_monthly == 0:
            case.income_monthly = app.income_monthly

        # Stage 2: Validation
        case = await _run_stage_with_timeout(
            "ValidationAgent",
            run_validation(case),
            case=case,
        )

        # Stage 3: Severity & Impact
        case = await _run_stage_with_timeout(
            "SeverityImpactAgent",
            run_severity_impact(case),
            case=case,
        )

        # Stage 4: Action Generation
        case = await _run_stage_with_timeout(
            "ActionAgent",
            run_action(case),
            case=case,
        )

        # Stage 5: Volunteer & SMS Recommendation (NO auto-dispatch!)
        case = await _run_stage_with_timeout(
            "DispatchAgent",
            run_dispatch_recommendation(case, volunteers=volunteer_dicts, ticket_id=app.ticket_id),
            case=case,
        )

        gemini_calls = get_case_gemini_calls()
        now = datetime.now(timezone.utc)

        # Persist extracted fields back onto Application
        if case.applicant_name:
            app.applicant_name = case.applicant_name
        if case.phone:
            app.phone = case.phone
        if case.location_normalized:
            app.location_normalized = case.location_normalized
        if case.crisis_type:
            app.crisis_type = case.crisis_type
        app.family_size = case.family_size
        app.income_monthly = case.income_monthly
        app.has_children = case.has_children
        app.medical_emergency = case.medical_emergency
        if case.language_detected:
            app.language_detected = (
                case.language_detected.value
                if hasattr(case.language_detected, "value")
                else str(case.language_detected)
            )
        if case.description_en:
            app.description_en = case.description_en

        # Match recommended volunteer UUID from DB list
        rec_vol_id: Optional[uuid.UUID] = None
        if case.volunteer_assigned:
            for v in avail_vols:
                if v.full_name.strip().lower() == case.volunteer_assigned.strip().lower():
                    rec_vol_id = v.id
                    break

        # Persist AIAssessment
        assessment.pipeline_status = (
            PipelineStatus.PARTIAL if case.stage_errors else PipelineStatus.COMPLETED
        )
        assessment.pipeline_stage = case.pipeline_stage
        assessment.validation_status = (
            case.validation_status.value if case.validation_status else None
        )
        assessment.validation_reasons = list(case.validation_reasons or [])
        assessment.fraud_signals = list(case.fraud_signals or [])
        assessment.severity_score = case.severity_score
        assessment.severity_level = case.severity_level.value if case.severity_level else None
        assessment.time_sensitivity = (
            case.time_sensitivity.value if case.time_sensitivity else None
        )
        assessment.key_insight = case.key_insight
        assessment.scoring_breakdown = case.scoring_breakdown
        assessment.compound_crisis_detected = bool(case.compound_crisis_detected)
        assessment.delay_consequence = case.delay_consequence
        assessment.location_risk_factor = case.location_risk_factor
        assessment.recommended_action_plan = case.action_plan
        assessment.recommended_resource = case.resource_request
        assessment.recommended_volunteer_profile = case.volunteer_profile_request
        assessment.recommended_volunteer_id = rec_vol_id
        assessment.suggested_sms_draft = case.sms_draft
        assessment.stage_errors = list(case.stage_errors or [])
        assessment.gemini_calls_count = gemini_calls
        assessment.processed_at = now

        # Persist AgentTrace entries for this run
        for t in case.agent_trace:
            db.add(
                AgentTrace(
                    application_id=app.id,
                    run_number=run_number,
                    agent_name=t.agent,
                    action=t.action[:160],
                    reasoning=t.reasoning,
                    tool_calls=list(t.tool_calls or []),
                    output_summary=t.output_summary,
                )
            )

        # Decide final WorkflowStatus & auto-objection notification
        intake_failed = case.pipeline_stage == "INTAKE_FAILED"
        is_incomplete = (
            intake_failed
            or case.validation_status == ValidationStatus.NEED_MORE_INFO
            or not app.crisis_type
        )
        can_raise_ai_objection = (
            is_incomplete
            and not was_reception_objection
            and app.resubmission_count < settings.MAX_AI_RESUBMISSIONS
        )

        # Re-read live workflow_status before transitioning: if Reception/Admin
        # manually triaged or completed the case while AI was running, do not
        # regress its workflow_status back to PENDING_REVIEW / OBJECTION_RAISED.
        live_status = (
            await db.execute(
                select(Application.workflow_status).where(Application.id == app.id)
            )
        ).scalar_one_or_none()
        if live_status not in (
            WorkflowStatus.SUBMITTED,
            WorkflowStatus.AI_PROCESSING,
            WorkflowStatus.OBJECTION_RAISED,
        ):
            await db.commit()
            logger.info(
                "[Orchestrator] Skipped workflow transition for %s (already %s)",
                app.ticket_id,
                live_status.value if live_status else "unknown",
            )
            return

        if can_raise_ai_objection:
            reasons = list(case.validation_reasons or [])
            if intake_failed and not reasons:
                reasons.append("We could not extract your details clearly. Please add your location, phone, and problem details.")
            if not app.crisis_type and not any("crisis" in r.lower() for r in reasons):
                reasons.append("Please specify the type of help needed (food, medical, education, emergency_cash, flood_relief, shelter, or other).")
            if not reasons:
                reasons.append("Additional information is required to review your application.")

            app.workflow_status = WorkflowStatus.OBJECTION_RAISED
            app.objection_source = ObjectionSource.AI
            app.objection_reasons = reasons
            app.objection_raised_at = now

            db.add(
                ApplicationStatusLog(
                    application_id=app.id,
                    from_status=prev_workflow_status.value,
                    to_status=WorkflowStatus.OBJECTION_RAISED.value,
                    changed_by_id=None,
                    note="AI flagged incomplete information: " + "; ".join(reasons),
                )
            )
            await db.commit()

            # Send auto Push Notification to User App
            await notification_service.notify_application_event(
                db,
                user_id=app.applicant_user_id,
                application_id=app.id,
                ticket_id=app.ticket_id,
                event_type=NotificationEvent.OBJECTION_RAISED,
                title=f"Action Required: {app.ticket_id}",
                body=f"Please update your application: {'; '.join(reasons[:2])}",
                extra_data={
                    "workflow_status": WorkflowStatus.OBJECTION_RAISED.value,
                    "objection_reasons": "; ".join(reasons[:3]),
                },
            )
        elif intake_failed and app.resubmission_count >= settings.MAX_AI_RESUBMISSIONS:
            app.workflow_status = WorkflowStatus.AI_FAILED
            db.add(
                ApplicationStatusLog(
                    application_id=app.id,
                    from_status=prev_workflow_status.value,
                    to_status=WorkflowStatus.AI_FAILED.value,
                    changed_by_id=None,
                    note="Intake failed after max resubmissions; routed to Reception manual triage.",
                )
            )
            await db.commit()
            await notification_service.notify_staff_roles(
                db,
                application_id=app.id,
                ticket_id=app.ticket_id,
                event_type=NotificationEvent.AI_FAILED,
                title=f"AI Assessment Failed: {app.ticket_id}",
                body=f"Case {app.ticket_id} could not be processed by AI pipeline. Manual review required.",
                extra_data={
                    "workflow_status": WorkflowStatus.AI_FAILED.value,
                    "error_message": "Intake failed after max resubmissions.",
                },
            )
        else:
            app.workflow_status = WorkflowStatus.PENDING_REVIEW
            app.objection_source = None
            app.objection_reasons = []
            db.add(
                ApplicationStatusLog(
                    application_id=app.id,
                    from_status=prev_workflow_status.value,
                    to_status=WorkflowStatus.PENDING_REVIEW.value,
                    changed_by_id=None,
                    note=(
                        "AI pipeline completed; awaiting Reception review."
                        if not is_incomplete
                        else "Max AI resubmissions reached; routed to Reception for human review."
                    ),
                )
            )
            await db.commit()

        logger.info(
            "[Orchestrator] Done application_id=%s ticket=%s workflow=%s gemini_calls=%d",
            app.id,
            app.ticket_id,
            app.workflow_status.value,
            gemini_calls,
        )

    except Exception as exc:
        logger.exception("[Orchestrator] Fatal error for application %s: %s", application_id, exc)
        await db.rollback()

        app = (
            await db.execute(select(Application).where(Application.id == application_id))
        ).scalar_one_or_none()
        assessment = (
            await db.execute(select(AIAssessment).where(AIAssessment.application_id == application_id))
        ).scalar_one_or_none()

        if assessment:
            assessment.pipeline_status = PipelineStatus.FAILED
            assessment.pipeline_stage = "orchestrator_error"
            assessment.stage_errors = [*(assessment.stage_errors or []), f"Fatal error: {exc}"]
            assessment.processed_at = datetime.now(timezone.utc)
        if app and app.workflow_status in (
            WorkflowStatus.SUBMITTED,
            WorkflowStatus.AI_PROCESSING,
            WorkflowStatus.OBJECTION_RAISED,
        ):
            app.workflow_status = WorkflowStatus.AI_FAILED
            db.add(
                ApplicationStatusLog(
                    application_id=app.id,
                    from_status=prev_workflow_status.value,
                    to_status=WorkflowStatus.AI_FAILED.value,
                    changed_by_id=None,
                    note=f"AI worker fatal error: {exc}",
                )
            )
        await db.commit()
        if app is not None and app.workflow_status == WorkflowStatus.AI_FAILED:
            await notification_service.notify_staff_roles(
                db,
                application_id=app.id,
                ticket_id=app.ticket_id,
                event_type=NotificationEvent.AI_FAILED,
                title=f"AI Assessment Failed: {app.ticket_id}",
                body=f"Case {app.ticket_id} could not be processed by AI pipeline. Manual review required.",
                extra_data={
                    "workflow_status": WorkflowStatus.AI_FAILED.value,
                    "error_message": str(exc)[:200],
                },
            )
