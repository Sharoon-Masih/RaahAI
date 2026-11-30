# agents/action/agent.py
# ============================================================
# Action Agent — Stage 4 of 5
# Generates action plans and resource requests.
# ============================================================

from __future__ import annotations

import logging
from datetime import datetime, timezone

from backend.src.ai_pipeline.contracts import (
    CaseObject,
    DispatchStatus,
    TraceObject,
    ValidationStatus,
)

logger = logging.getLogger(__name__)

async def run(case: CaseObject) -> CaseObject:
    """Run Action Agent on a CaseObject."""
    from backend.src.ai_pipeline.gemini_client import is_gemini_enabled_for, run_agent_prompt
    from backend.src.common.config import settings
    from backend.src.ai_pipeline.agents.action.prompt import ACTION_AGENT_SYSTEM_PROMPT

    logger.info(f"[ActionAgent] Processing case {case.case_id}...")

    if (
        case.dispatch_status == DispatchStatus.FAILED
        or case.validation_status == ValidationStatus.INVALID
        or case.pipeline_stage in ("INTAKE_FAILED", "intake_error")
    ):
        case.pipeline_stage = "action_agent"
        case.append_trace(TraceObject(
            agent="ActionAgent",
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="SKIPPED",
            reasoning="Case is INVALID or FAILED.",
            tool_calls=[],
            output_summary="Skipped action generation.",
        ))
        return case

    user_message = (
        f"Generate action plan for:\n\n"
        f"Crisis Type: {case.crisis_type}\n"
        f"Family Size: {case.family_size}\n"
        f"Severity Level: {case.severity_level}\n"
        f"Time Sensitivity: {case.time_sensitivity}\n"
        f"Medical Emergency: {case.medical_emergency}\n"
        f"Description: {case.description_en}\n"
    )

    used_gemini = is_gemini_enabled_for("action")
    result = None
    if used_gemini:
        result = await run_agent_prompt(
            system_prompt=ACTION_AGENT_SYSTEM_PROMPT,
            user_message=user_message,
            temperature=0.3,
            model_name=settings.GEMINI_MODEL,
        )

    if result is None:
        crisis_label = str(case.crisis_type or "emergency").replace("_", " ")
        result = {
            "action_plan": (
                f"1. Contact family ({case.phone or 'no phone'}) to confirm {crisis_label} needs.\n"
                f"2. Dispatch nearest volunteer in {case.location_normalized or 'area'}."
            ),
            "resource_request": f"Standard {crisis_label} relief package for family of {case.family_size}.",
            "volunteer_profile_request": f"Available field volunteer in {case.location_normalized or 'applicant area'}.",
        }

    case.action_plan = result.get("action_plan")
    case.resource_request = result.get("resource_request")
    case.volunteer_profile_request = result.get("volunteer_profile_request")
    case.pipeline_stage = "action_agent"

    case.append_trace(TraceObject(
        agent="ActionAgent",
        timestamp=datetime.now(timezone.utc).isoformat(),
        action="Generated Action Plan",
        reasoning="Based on severity and crisis type.",
        tool_calls=["gemini_api"] if used_gemini else ["deterministic_planner"],
        output_summary="Action plan and resource request generated.",
    ))

    logger.info(f"[ActionAgent] Done. case_id={case.case_id}")
    return case
