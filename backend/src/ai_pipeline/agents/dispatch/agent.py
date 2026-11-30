# agents/dispatch/agent.py
# ============================================================
# Dispatch Recommendation Agent — Stage 5 of 5
# Recommends best available volunteer, generates ticket reference
# and Roman Urdu SMS draft for Reception/Admin approval.
#
# STATELESS: Does NOT write to any DB or external sheet.
# Final approval & volunteer assignment happen via Reception API.
# ============================================================

from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import Optional

from backend.src.ai_pipeline.contracts import (
    CaseObject,
    DispatchStatus,
    TraceObject,
    ValidationStatus,
)

logger = logging.getLogger(__name__)


def _select_volunteer(
    volunteers: list[dict],
    location: str | None,
) -> tuple[dict | None, bool]:
    """
    Select best volunteer from available volunteers:
    1. Case-insensitive location keyword match against 'city' and 'area'
    2. Fall back to least-loaded available volunteer
    """
    if not volunteers:
        return None, False

    if location:
        loc_words = [w.lower() for w in location.lower().replace(",", " ").split() if len(w) > 2]
        for v in volunteers:
            v_loc = f"{v.get('city', '')} {v.get('area', '')} {v.get('location', '')}".lower()
            if any(word in v_loc for word in loc_words):
                return v, True

    return volunteers[0], False


async def run(
    case: CaseObject,
    volunteers: Optional[list[dict]] = None,
    ticket_id: Optional[str] = None,
) -> CaseObject:
    """
    Generate dispatch recommendation (suggested volunteer + SMS draft).
    Does NOT mutate external databases.
    """
    from backend.src.ai_pipeline.gemini_client import is_gemini_enabled_for, run_agent_prompt
    from backend.src.common.config import settings
    from backend.src.ai_pipeline.agents.dispatch.prompt import DISPATCH_AGENT_SYSTEM_PROMPT

    effective_ticket = ticket_id or case.ticket_id or f"RAAH-{case.case_id.replace('-', '')[:8].upper()}"
    case.ticket_id = effective_ticket
    avail_volunteers = volunteers or []

    is_rejected = (
        case.dispatch_status == DispatchStatus.FAILED
        or case.validation_status == ValidationStatus.INVALID
        or case.pipeline_stage == "INTAKE_FAILED"
    )
    is_incomplete = (
        not is_rejected
        and (
            case.dispatch_status == DispatchStatus.PENDING_MANUAL
            or case.validation_status == ValidationStatus.NEED_MORE_INFO
            or case.severity_level is None
            or case.severity_score is None
        )
    )

    if is_rejected or is_incomplete:
        case.volunteer_assigned = None
        case.pipeline_stage = "dispatch_recommendation"
        case.append_trace(TraceObject(
            agent="DispatchAgent",
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="RECOMMENDATION_SKIPPED",
            reasoning=(
                f"Case status ({case.validation_status}) does not qualify for volunteer recommendation yet."
            ),
            tool_calls=[],
            output_summary=f"Skipped recommendation. Ticket: {effective_ticket}.",
        ))
        return case

    selected_volunteer, is_location_matched = _select_volunteer(avail_volunteers, case.location_normalized)

    volunteer_context = (
        f"Available volunteers: {[v.get('full_name', v.get('name', '')) + ' (' + str(v.get('city', '')) + ')' for v in avail_volunteers[:5]]}\n"
        f"Selected volunteer: {(selected_volunteer.get('full_name') or selected_volunteer.get('name')) if selected_volunteer else 'NONE'}\n"
        f"Applicant area: {case.location_normalized}\n"
        f"Crisis type: {case.crisis_type}\n"
        f"Time sensitivity: {case.time_sensitivity}\n"
        f"Applicant name: {case.applicant_name}\n"
        f"Ticket ID to use: {effective_ticket}\n"
        f"Case description: {case.description_en}\n"
    )

    used_gemini = is_gemini_enabled_for("dispatch")
    result = None
    if used_gemini:
        result = await run_agent_prompt(
            system_prompt=DISPATCH_AGENT_SYSTEM_PROMPT,
            user_message=volunteer_context,
            temperature=0.3,
            model_name=settings.GEMINI_MODEL,
        )

    if result is None:
        volunteer_name = (
            (selected_volunteer.get("full_name") or selected_volunteer.get("name") or "Volunteer")
            if selected_volunteer
            else "NO_VOLUNTEER_FOUND"
        )
        result = {
            "ticket_id": effective_ticket,
            "volunteer_id": str(selected_volunteer.get("id")) if selected_volunteer else None,
            "volunteer_name": volunteer_name,
            "sms_draft": (
                f"Assalam o Alaikum! Aapki application accept ho gayi. "
                f"Volunteer {volunteer_name} aap ke paas aa rahe hain. "
                f"Ticket: {effective_ticket}. RaahAI Team."
            )[:160],
            "reasoning": (
                "Location-matched volunteer recommended."
                if is_location_matched
                else "Fallback available volunteer recommended."
            ),
        }

    # Record AI recommendation (do NOT mark DISPATCHED — Reception/Admin approves!)
    rec_name = result.get("volunteer_name")
    if rec_name == "NO_VOLUNTEER_FOUND":
        rec_name = None
    case.volunteer_assigned = rec_name or (
        (selected_volunteer.get("full_name") or selected_volunteer.get("name")) if selected_volunteer else None
    )
    case.sms_draft = (result.get("sms_draft") or "")[:160] or None
    case.pipeline_stage = "dispatch_recommendation"

    case.append_trace(TraceObject(
        agent="DispatchAgent",
        timestamp=datetime.now(timezone.utc).isoformat(),
        action="DISPATCH_RECOMMENDED",
        reasoning=(
            f"Recommended volunteer: {case.volunteer_assigned or 'None available'}. "
            f"{result.get('reasoning', '')}"
        ),
        tool_calls=["gemini_api:sms_draft"] if used_gemini else ["deterministic_matcher"],
        output_summary=(
            f"Recommended={case.volunteer_assigned or 'NONE'}, Ticket={effective_ticket}, awaiting Reception approval."
        ),
    ))
    return case
