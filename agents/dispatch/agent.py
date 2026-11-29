# agents/dispatch/agent.py
# ============================================================
# Dispatch Agent — Stage 5 of 5 (FINAL ENGINE)
# Assigns volunteers, generates tickets, SMS, writes to Firebase.
#
# CONTRACT:
#   INPUT:  CaseObject (time_sensitivity populated)
#   OUTPUT: CaseObject with volunteer_assigned, ticket_id,
#           sms_draft, dispatch_status = DISPATCHED set
#
# THIS IS THE ONLY AGENT THAT WRITES TO FIREBASE (via FastAPI).
# ============================================================

from __future__ import annotations

import logging
from datetime import datetime, timezone

from shared.schemas import (
    CaseObject,
    DispatchStatus,
    TraceObject,
    ValidationStatus,
)

logger = logging.getLogger(__name__)


def _generate_ticket_id(case_id: str) -> str:
    ts = int(datetime.now(timezone.utc).timestamp())
    prefix = case_id.replace("-", "")[:6].upper()
    return f"TKT-{ts}-{prefix}"


def _select_volunteer(
    volunteers: list[dict],
    location: str | None,
) -> tuple[dict | None, bool]:
    """
    Select volunteer:
    1. Case-insensitive location keyword match against 'location' and 'area'
    2. Fall back to first available volunteer
    Returns (volunteer_dict, is_location_matched)
    """
    if not volunteers:
        return None, False

    if location:
        loc_words = [w.lower() for w in location.lower().replace(",", " ").split() if len(w) > 2]
        for v in volunteers:
            v_loc = str(v.get("location") or v.get("area") or "").lower()
            if any(word in v_loc for word in loc_words):
                return v, True

    # Fall back to first available volunteer
    return volunteers[0], False


async def run(case: CaseObject) -> CaseObject:
    """Run Dispatch Agent on a fully processed CaseObject."""
    from backend.services.gemini_service import is_gemini_enabled_for, run_agent_prompt
    from backend.services import firebase_service
    from backend.services.mcp_router import mcp_router
    from agents.dispatch.prompt import DISPATCH_AGENT_SYSTEM_PROMPT

    logger.info(f"[DispatchAgent] Processing case {case.case_id}...")

    # ── Generate ticket ID (always, even for failed cases) ───
    ticket_id = _generate_ticket_id(case.case_id)
    case.ticket_id = ticket_id

    # ── Target sheet and routing classification ──────────────
    # 1. Rejected: validation_status == INVALID, dispatch_status == FAILED, or INTAKE_FAILED
    # 2. Manual Review: NEED_MORE_INFO, unscored, or PENDING_MANUAL -> Fail UP to high_priority
    # 3. High Priority: HIGH/CRITICAL severity or IMMEDIATE/TODAY time sensitivity
    # 4. Low Priority: Valid scored cases below HIGH
    is_rejected = (
        case.dispatch_status == DispatchStatus.FAILED
        or case.validation_status == ValidationStatus.INVALID
        or case.pipeline_stage == "INTAKE_FAILED"
    )
    is_manual_review = (
        not is_rejected and (
            case.dispatch_status == DispatchStatus.PENDING_MANUAL
            or case.validation_status == ValidationStatus.NEED_MORE_INFO
            or case.severity_level is None
            or case.severity_score is None
        )
    )

    # ── Short-circuit: FAILED / INVALID cases ───────────────
    if is_rejected:
        case.dispatch_status = DispatchStatus.FAILED
        case.volunteer_assigned = None
        case.pipeline_stage = "dispatch_agent"
        target_sheet = "rejected"

        sheets_ok = False
        try:
            timestamp_str = datetime.now(timezone.utc).isoformat()
            sheets_payload = {
                "target_sheet": target_sheet,
                "case_id": case.case_id,
                "applicant_name": case.applicant_name,
                "phone": case.phone,
                "location": case.location_normalized,
                "crisis_type": case.crisis_type,
                "family_size": case.family_size,
                "income_monthly": case.income_monthly,
                "description_original": case.description_original or "",
                "description_en": case.description_en or "",
                "validation_status": str(case.validation_status.value) if case.validation_status else None,
                "validation_reasons": case.validation_reasons or [],
                "fraud_signals": case.fraud_signals or [],
                "severity_score": case.severity_score,
                "severity_level": str(case.severity_level.value) if case.severity_level else None,
                "time_sensitivity": str(case.time_sensitivity.value) if case.time_sensitivity else None,
                "key_insight": case.key_insight,
                "delay_consequence": case.delay_consequence,
                "action_plan": case.action_plan,
                "resource_request": case.resource_request,
                "ticket_id": ticket_id,
                "assigned_ngo_id": case.assigned_ngo_id,
                "timestamp": timestamp_str,
            }
            await mcp_router.route("sheets", "update_or_append_case", sheets_payload)
            logger.info(f"[DispatchAgent] Google Sheets updated successfully to rejected.")
            sheets_ok = True
        except Exception as exc:
            logger.error(f"[DispatchAgent] Google Sheets update failed on rejected case: {exc}")

        case.append_trace(TraceObject(
            agent="DispatchAgent",
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="DISPATCH_SKIPPED",
            reasoning=(
                f"Case is FAILED or INVALID. "
                f"Ticket {ticket_id} generated for tracking. No volunteer assigned."
            ),
            tool_calls=["sheets_mcp:update_row"] if sheets_ok else [],
            output_summary=f"FAILED. Ticket: {ticket_id}. No dispatch. Sheet updated.",
        ))
        await _persist_to_firebase(case, ticket_id, dispatch_log=None)
        return case

    # ── Short-circuit: PENDING_MANUAL / NEED_MORE_INFO / UNSCORED (Fail UP) ──
    if is_manual_review:
        case.dispatch_status = DispatchStatus.PENDING_MANUAL
        case.volunteer_assigned = None
        case.pipeline_stage = "dispatch_agent"
        target_sheet = "needs_review"  # Dedicated human review tab — not mixed with high-priority valid cases

        sheets_ok = False
        try:
            timestamp_str = datetime.now(timezone.utc).isoformat()
            sheets_payload = {
                "target_sheet": target_sheet,
                "case_id": case.case_id,
                "applicant_name": case.applicant_name,
                "phone": case.phone,
                "location": case.location_normalized,
                "crisis_type": case.crisis_type,
                "family_size": case.family_size,
                "income_monthly": case.income_monthly,
                "description_original": case.description_original or "",
                "description_en": case.description_en or "",
                "validation_status": str(case.validation_status.value) if case.validation_status else "NEED_MORE_INFO",
                "validation_reasons": case.validation_reasons or ["Requires manual human review."],
                "fraud_signals": case.fraud_signals or [],
                "severity_score": case.severity_score,
                "severity_level": str(case.severity_level.value) if case.severity_level else None,
                "time_sensitivity": str(case.time_sensitivity.value) if case.time_sensitivity else None,
                "key_insight": case.key_insight or "Pending manual review",
                "delay_consequence": case.delay_consequence,
                "action_plan": case.action_plan,
                "resource_request": case.resource_request,
                "ticket_id": ticket_id,
                "assigned_ngo_id": case.assigned_ngo_id,
                "timestamp": timestamp_str,
            }
            await mcp_router.route("sheets", "update_or_append_case", sheets_payload)
            logger.info(f"[DispatchAgent] Google Sheets updated successfully to {target_sheet} (manual review).")
            sheets_ok = True
        except Exception as exc:
            logger.error(f"[DispatchAgent] Google Sheets update failed on manual review case: {exc}")

        case.append_trace(TraceObject(
            agent="DispatchAgent",
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="ROUTED_MANUAL_REVIEW",
            reasoning=(
                f"Case requires human review (validation_status={case.validation_status}, "
                f"severity={case.severity_level}). Routed to needs_review sheet as PENDING_MANUAL."
            ),
            tool_calls=["sheets_mcp:update_row"] if sheets_ok else [],
            output_summary=f"PENDING_MANUAL. Ticket: {ticket_id}. Routed for human review.",
        ))
        await _persist_to_firebase(case, ticket_id, dispatch_log=None)
        return case

    # Determine sheet for validated, scored cases
    if (
        (case.severity_level and case.severity_level.value in ["HIGH", "CRITICAL"])
        or (case.time_sensitivity and case.time_sensitivity.value in ["IMMEDIATE", "TODAY"])
    ):
        target_sheet = "high_priority"
    else:
        target_sheet = "low_priority"

    # ── Fetch available volunteers from Firebase ─────────────
    try:
        volunteers = await firebase_service.get_available_volunteers()
    except Exception as exc:
        logger.warning(f"[DispatchAgent] Volunteer fetch failed: {exc}")
        volunteers = []

    selected_volunteer, is_location_matched = _select_volunteer(volunteers, case.location_normalized)

    # ── Build Gemini prompt with volunteer context ───────────
    volunteer_context = (
        f"Available volunteers: {[v.get('name') + ' (' + v.get('area', '') + ')' for v in volunteers[:5]]}\n"
        f"Selected volunteer: {selected_volunteer.get('name') if selected_volunteer else 'NONE'}\n"
        f"Applicant area: {case.location_normalized}\n"
        f"Crisis type: {case.crisis_type}\n"
        f"Time sensitivity: {case.time_sensitivity}\n"
        f"Applicant name: {case.applicant_name}\n"
        f"Ticket ID to use: {ticket_id}\n"
        f"Case description: {case.description_en}\n"
    )

    used_gemini = is_gemini_enabled_for("dispatch")
    result = None
    if used_gemini:
        result = await run_agent_prompt(
            system_prompt=DISPATCH_AGENT_SYSTEM_PROMPT,
            user_message=volunteer_context,
            temperature=0.4,
            model_name="gemini-3.1-flash-lite",
        )

    # ── Fallback if Gemini fails or GEMINI_AGENTS excludes 'dispatch' ──
    if result is None:
        volunteer_name = (
            selected_volunteer.get("name", "Volunteer")
            if selected_volunteer else "NO_VOLUNTEER_FOUND"
        )
        vol_id = (
            selected_volunteer.get("volunteer_id") or selected_volunteer.get("id")
            if selected_volunteer else None
        )
        reason_prefix = (
            "Deterministic dispatch (GEMINI_AGENTS)."
            if not used_gemini
            else "Fallback dispatch — Gemini unavailable."
        )
        result = {
            "ticket_id": ticket_id,
            "volunteer_id": vol_id,
            "volunteer_name": volunteer_name,
            "sms_draft": (
                f"Assalam o Alaikum! Aapki application accept ho gayi. "
                f"Volunteer {volunteer_name} aap ke paas aa rahe hain. "
                f"Ticket: {ticket_id}. RaahAI Team."
            )[:160],
            "volunteer_instruction": (
                f"Please visit {case.location_normalized or 'applicant location'} "
                f"to assist with {case.crisis_type} case. Ticket: {ticket_id}."
            ),
            "dispatch_status": "DISPATCHED" if selected_volunteer else "PENDING_MANUAL",
            "reasoning": (
                reason_prefix +
                ("" if is_location_matched else f" (Fallback: no volunteer in '{case.location_normalized}', selected available volunteer).")
            ),
        }

    # ── Apply results to CaseObject ──────────────────────────
    case.volunteer_assigned = result.get("volunteer_name")
    case.sms_draft = result.get("sms_draft")

    # Never overwrite FAILED or PENDING_MANUAL with DISPATCHED
    if case.dispatch_status not in (DispatchStatus.FAILED, DispatchStatus.PENDING_MANUAL):
        status_str = result.get("dispatch_status", "DISPATCHED" if selected_volunteer else "PENDING_MANUAL")
        try:
            case.dispatch_status = DispatchStatus(status_str)
        except ValueError:
            case.dispatch_status = DispatchStatus.DISPATCHED if selected_volunteer else DispatchStatus.PENDING_MANUAL

    case.pipeline_stage = "dispatch_agent"

    vol_id = (
        result.get("volunteer_id")
        or (selected_volunteer.get("volunteer_id") or selected_volunteer.get("id") if selected_volunteer else None)
    )

    # ── Build dispatch log for Firebase ─────────────────────
    dispatch_log = {
        "case_id": case.case_id,
        "ticket_id": ticket_id,
        "volunteer_id": vol_id,
        "volunteer_name": case.volunteer_assigned,
        "severity_score": case.severity_score,
        "severity_level": str(case.severity_level.value) if case.severity_level else None,
        "time_sensitivity": str(case.time_sensitivity.value) if case.time_sensitivity else None,
        "crisis_type": case.crisis_type,
        "dispatched_at": datetime.now(timezone.utc).isoformat(),
        "sms_draft": case.sms_draft,
        "action_summary": result.get("reasoning", ""),
        "volunteer_instruction": result.get("volunteer_instruction", ""),
    }

    # ── Update Google Sheets ─────────────────────────────────
    # Recheck target sheet classification
    is_rejected = (
        case.dispatch_status == DispatchStatus.FAILED
        or case.validation_status == ValidationStatus.INVALID
        or case.pipeline_stage == "INTAKE_FAILED"
    )
    if is_rejected:
        target_sheet = "rejected"
    elif (
        (case.severity_level and case.severity_level.value in ["HIGH", "CRITICAL"])
        or (case.time_sensitivity and case.time_sensitivity.value in ["IMMEDIATE", "TODAY"])
    ):
        target_sheet = "high_priority"
    else:
        target_sheet = "low_priority"

    try:
        sheets_payload = {
            "target_sheet": target_sheet,
            "case_id": case.case_id,
            "applicant_name": case.applicant_name,
            "phone": case.phone,
            "location": case.location_normalized,
            "crisis_type": case.crisis_type,
            "family_size": case.family_size,
            "income_monthly": case.income_monthly,
            "description_original": case.description_original or "",
            "description_en": case.description_en or "",
            "validation_status": str(case.validation_status.value) if case.validation_status else None,
            "validation_reasons": case.validation_reasons or [],
            "fraud_signals": case.fraud_signals or [],
            "severity_score": case.severity_score,
            "severity_level": str(case.severity_level.value) if case.severity_level else None,
            "time_sensitivity": str(case.time_sensitivity.value) if case.time_sensitivity else None,
            "key_insight": case.key_insight,
            "delay_consequence": case.delay_consequence,
            "action_plan": case.action_plan,
            "resource_request": case.resource_request,
            "ticket_id": ticket_id,
            "assigned_ngo_id": case.assigned_ngo_id,
            "timestamp": dispatch_log["dispatched_at"],
        }
        await mcp_router.route("sheets", "update_or_append_case", sheets_payload)
        logger.info(f"[DispatchAgent] Google Sheets updated successfully to {target_sheet}.")
        sheets_ok = True
    except Exception as exc:
        logger.error(f"[DispatchAgent] Google Sheets update failed: {exc}")
        sheets_ok = False

    # ── Append trace ─────────────────────────────────────────
    tool_calls = [
        "firebase_firestore:volunteers_query (via FastAPI)",
        "gemini_api:sms_generation" if used_gemini else "deterministic_dispatcher",
    ]
    if sheets_ok:
        tool_calls.append("sheets_mcp:update_row")
    tool_calls.extend([
        "firebase_firestore:dispatch_log_insert (via FastAPI)",
        "firebase_firestore:case_update (via FastAPI)",
    ])
    
    case.append_trace(TraceObject(
        agent="DispatchAgent",
        timestamp=datetime.now(timezone.utc).isoformat(),
        action=f"Full dispatch executed: {case.dispatch_status}",
        reasoning=(
            f"Case {case.case_id}: {case.severity_level} severity "
            f"({case.severity_score}/10), time sensitivity: {case.time_sensitivity}. "
            f"Volunteer: {case.volunteer_assigned}. Ticket: {ticket_id}. "
            f"Reasoning: {result.get('reasoning', '')}"
        ),
        tool_calls=tool_calls,
        output_summary=(
            f"{case.dispatch_status}. Volunteer: {case.volunteer_assigned}. "
            f"Ticket: {ticket_id}. SMS drafted. Firebase logged." +
            (" Sheet updated." if sheets_ok else "")
        ),
    ))

    # ── Persist to Firebase ──────────────────────────────────
    await _persist_to_firebase(case, ticket_id, dispatch_log)

    logger.info(
        f"[DispatchAgent] Done. case_id={case.case_id} "
        f"status={case.dispatch_status} volunteer={case.volunteer_assigned}"
    )
    return case


async def _persist_to_firebase(
    case: CaseObject,
    ticket_id: str,
    dispatch_log: dict | None,
) -> None:
    """Write final case state and dispatch log to Firebase via firebase_service."""
    from backend.services import firebase_service

    try:
        await firebase_service.upsert_case(case.to_firestore_dict())
        logger.info(f"[DispatchAgent] Firebase case/{case.case_id} upserted.")
    except Exception as exc:
        logger.error(
            f"[DispatchAgent] Firebase case upsert failed: {exc}. "
            f"Case payload: {case.to_firestore_dict()}"
        )

    if dispatch_log:
        try:
            await firebase_service.write_dispatch_log(ticket_id, dispatch_log)
            logger.info(f"[DispatchAgent] Firebase dispatch_logs/{ticket_id} written.")
        except Exception as exc:
            logger.error(f"[DispatchAgent] Firebase dispatch log write failed: {exc}")
