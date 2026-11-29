# backend/services/pipeline.py
# ============================================================
# Pipeline Orchestrator — runs all 5 agents sequentially.
# Called by the /submit-case endpoint.
#
# ORDER (strictly enforced):
#   1. Intake Agent
#   2. Validation Agent
#   3. Severity & Impact Agent
#   4. Action Generation Agent
#   5. Dispatch Agent
#
# RULES:
#   - Sequential only — no parallel mutation
#   - No agent is skipped (failed cases pass through)
#   - Every failure is logged — cases are never dropped
# ============================================================

from __future__ import annotations

import asyncio
from datetime import datetime, timezone
import hashlib
import logging
import os
import time
import uuid
from typing import Optional, Dict, Tuple

from shared.schemas import (
    CaseObject,
    CrisisType,
    DispatchStatus,
    SeverityLevel,
    TimeSensitivity,
    TraceObject,
    ValidationStatus,
)

logger = logging.getLogger(__name__)

# In-memory TTL cache for deduplication (10 minute TTL)
# Key: dedup_hash, Value: (timestamp, CaseObject)
_DEDUP_CACHE: Dict[str, Tuple[float, CaseObject]] = {}
DEDUP_WINDOW_SECONDS = 600.0


def compute_dedup_hash(
    phone: Optional[str],
    crisis_type: Optional[str],
    description: Optional[str],
) -> str:
    """Hash normalized phone, crisis_type, and description for deduplication."""
    norm_phone = "".join(filter(str.isdigit, phone or ""))[-10:]
    norm_crisis = (crisis_type or "").strip().lower()
    norm_desc = (description or "").strip().lower()[:200]
    raw_key = f"{norm_phone}:{norm_crisis}:{norm_desc}"
    return hashlib.sha256(raw_key.encode("utf-8")).hexdigest()


def check_dedup_cache(dedup_hash: str) -> Optional[CaseObject]:
    """Check in-memory TTL cache for existing case."""
    now = time.time()
    # Clean expired
    expired = [k for k, (ts, _) in _DEDUP_CACHE.items() if now - ts > DEDUP_WINDOW_SECONDS]
    for k in expired:
        _DEDUP_CACHE.pop(k, None)

    if dedup_hash in _DEDUP_CACHE:
        ts, existing_case = _DEDUP_CACHE[dedup_hash]
        if now - ts <= DEDUP_WINDOW_SECONDS:
            return existing_case
    return None


def store_dedup_cache(dedup_hash: str, case: CaseObject) -> None:
    """Store case in deduplication cache."""
    _DEDUP_CACHE[dedup_hash] = (time.time(), case)


async def _wait_for_rate_limit(min_interval: float = 1.0) -> None:
    """Non-blocking rate limiter: only sleep if a Gemini call was made recently.
    NOTE: This is now superseded by the asyncio.Semaphore in gemini_service.
    Kept as a lightweight guard between pipeline stages in case two stages
    are called back-to-back faster than the semaphore can kick in.
    """
    from backend.services.gemini_service import time_since_last_gemini_call
    elapsed = time_since_last_gemini_call()
    if elapsed < min_interval:
        await asyncio.sleep(min_interval - elapsed)


async def run_intake_stage(
    raw_input: str,
    submission_source: str = "web_form",
    assigned_ngo_id: Optional[str] = None,
) -> Tuple[CaseObject, bool]:
    """
    Run Stage 1 (Intake), deduplication check, and initial Firestore write.

    Returns:
        (case, is_dedup): The CaseObject and whether it matched an existing deduplicated case.
    """
    from backend.services import firebase_service
    from backend.services.gemini_service import reset_case_gemini_calls

    reset_case_gemini_calls()
    logger.info(f"[Pipeline] Intake starting. source={submission_source} len={len(raw_input)}")

    # ── Stage 1: Intake Agent ────────────────────────────────
    case = await _run_stage(
        stage_name="IntakeAgent",
        coro=_run_intake(raw_input, submission_source),
        raw_input=raw_input,
        submission_source=submission_source,
        assigned_ngo_id=assigned_ngo_id,
    )
    if assigned_ngo_id:
        case.assigned_ngo_id = assigned_ngo_id

    # Compute and set deduplication hash
    dedup_hash = compute_dedup_hash(case.phone, case.crisis_type, case.description_original)
    case.dedup_hash = dedup_hash

    # Check deduplication
    existing_case = check_dedup_cache(dedup_hash)
    if existing_case:
        # Only skip processing for active/reviewed statuses. FAILED duplicates must be reprocessed.
        if existing_case.dispatch_status in (
            DispatchStatus.DISPATCHED,
            DispatchStatus.PROCESSING,
            DispatchStatus.PENDING_MANUAL,
        ):
            logger.info(
                f"[Pipeline] Duplicate detected in-memory for hash {dedup_hash}. "
                f"Returning existing case {existing_case.case_id} "
                f"(status={existing_case.dispatch_status})."
            )
            return existing_case, True
        else:
            # FAILED duplicate: evict cache and reprocess
            _DEDUP_CACHE.pop(dedup_hash, None)
            logger.info(
                f"[Pipeline] FAILED duplicate {existing_case.case_id} re-submitted. "
                f"Reprocessing (evicting from dedup cache)."
            )

    # Also check Firestore for duplicate if configured
    try:
        db_dup = await firebase_service.find_case_by_dedup_hash(dedup_hash)
        if db_dup and db_dup.get("case_id") != case.case_id:
            dup_status = db_dup.get("dispatch_status", "")
            if dup_status in ("DISPATCHED", "PROCESSING", "PENDING_MANUAL"):
                logger.info(
                    f"[Pipeline] Duplicate detected in Firestore for hash {dedup_hash}. "
                    f"Returning existing case {db_dup['case_id']} (status={dup_status})."
                )
                try:
                    cached_case = CaseObject(**db_dup)
                    store_dedup_cache(dedup_hash, cached_case)
                    return cached_case, True
                except Exception:
                    pass
            else:
                logger.info(
                    f"[Pipeline] Firestore dup {db_dup['case_id']} is {dup_status} — reprocessing."
                )
    except Exception as exc:
        logger.warning(f"[Pipeline] Dedup Firestore check error: {exc}")

    # Set processing status at pipeline start if valid
    # Protect PENDING_MANUAL (e.g. unknown crisis_type) — do NOT override with PROCESSING
    if case.dispatch_status not in (DispatchStatus.FAILED, DispatchStatus.PENDING_MANUAL):
        case.dispatch_status = DispatchStatus.PROCESSING

    # Store into dedup cache
    store_dedup_cache(dedup_hash, case)

    # Persist immediately after Stage 1 (Intake)
    try:
        await firebase_service.upsert_case(case.to_firestore_dict())
    except Exception as exc:
        logger.error(f"[Pipeline] Firestore upsert after Intake failed: {exc}")
        case.stage_errors.append(f"Firestore upsert after Intake failed: {exc}")

    return case, False


async def run_downstream_stages(
    case: CaseObject,
    raw_input: str = "",
    submission_source: str = "web_form",
    assigned_ngo_id: Optional[str] = None,
) -> CaseObject:
    """
    Execute stages 2 through 5 (Validation, Severity, Action, Dispatch).
    Safe for background task execution — never raises unhandled exceptions.
    On crash, marks case PENDING_MANUAL, updates Firestore, and logs.
    """
    from backend.services import firebase_service

    try:
        await _wait_for_rate_limit(0.5)

        # ── Stage 2: Validation Agent ────────────────────────────
        case = await _run_stage(
            stage_name="ValidationAgent",
            coro=_run_validation(case),
            case=case,
            raw_input=raw_input,
            submission_source=submission_source,
            assigned_ngo_id=assigned_ngo_id,
        )
        try:
            await firebase_service.upsert_case(case.to_firestore_dict())
        except Exception as exc:
            logger.error(f"[Pipeline] Firestore upsert after Validation failed: {exc}")

        await _wait_for_rate_limit(0.5)

        # ── Stage 3: Severity & Impact Agent ─────────────────────
        case = await _run_stage(
            stage_name="SeverityImpactAgent",
            coro=_run_severity_impact(case),
            case=case,
            raw_input=raw_input,
            submission_source=submission_source,
            assigned_ngo_id=assigned_ngo_id,
        )
        try:
            await firebase_service.upsert_case(case.to_firestore_dict())
        except Exception as exc:
            logger.error(f"[Pipeline] Firestore upsert after Severity failed: {exc}")

        await _wait_for_rate_limit(0.5)

        # ── Stage 4: Action Generation Agent ─────────────────────
        case = await _run_stage(
            stage_name="ActionAgent",
            coro=_run_action(case),
            case=case,
            raw_input=raw_input,
            submission_source=submission_source,
            assigned_ngo_id=assigned_ngo_id,
        )
        try:
            await firebase_service.upsert_case(case.to_firestore_dict())
        except Exception as exc:
            logger.error(f"[Pipeline] Firestore upsert after Action failed: {exc}")

        await _wait_for_rate_limit(0.5)

        # ── Stage 5: Dispatch Agent ──────────────────────────────
        case = await _run_stage(
            stage_name="DispatchAgent",
            coro=_run_dispatch(case),
            case=case,
            raw_input=raw_input,
            submission_source=submission_source,
            assigned_ngo_id=assigned_ngo_id,
        )

        # Log per-case Gemini request count in trace
        from backend.services.gemini_service import get_case_gemini_calls
        gemini_calls = get_case_gemini_calls()
        case.append_trace(TraceObject(
            agent="Pipeline",
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="PIPELINE_METRICS",
            reasoning=f"Pipeline completed with {gemini_calls} Gemini API request(s).",
            tool_calls=[],
            output_summary=f"gemini_calls={gemini_calls}, status={case.dispatch_status}",
        ))

        try:
            await firebase_service.upsert_case(case.to_firestore_dict())
        except Exception as exc:
            logger.error(f"[Pipeline] Firestore upsert after Dispatch failed: {exc}")

        # Update cache with completed state
        if case.dedup_hash:
            store_dedup_cache(case.dedup_hash, case)

        logger.info(
            f"[Pipeline] Background stages completed. case_id={case.case_id} "
            f"status={case.dispatch_status} ticket={case.ticket_id} gemini_calls={gemini_calls}"
        )
        return case

    except Exception as exc:
        logger.error(f"[Pipeline] Fatal error in downstream stages for {case.case_id}: {exc}", exc_info=True)
        case.dispatch_status = DispatchStatus.PENDING_MANUAL
        case.stage_errors.append(f"Downstream crash: {exc}")
        case.append_trace(TraceObject(
            agent="Pipeline",
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="CRASH_RECOVERY",
            reasoning=f"Downstream execution crashed: {exc}. Marked PENDING_MANUAL for human triage.",
            tool_calls=[],
            output_summary=f"Crash recovery applied. Status: {case.dispatch_status}.",
        ))
        try:
            await firebase_service.upsert_case(case.to_firestore_dict())
        except Exception as db_exc:
            logger.error(f"[Pipeline] Firestore upsert during crash recovery failed: {db_exc}")
        return case


async def run_pipeline(
    raw_input: str,
    submission_source: str = "web_form",
    assigned_ngo_id: Optional[str] = None,
) -> CaseObject:
    """
    Run the full 5-agent pipeline synchronously on a raw text input.
    """
    case, is_dedup = await run_intake_stage(raw_input, submission_source, assigned_ngo_id)
    if is_dedup:
        return case

    return await run_downstream_stages(case, raw_input, submission_source, assigned_ngo_id)


# ── Individual agent wrappers ────────────────────────────────

async def _run_intake(raw_input: str, submission_source: str) -> CaseObject:
    from agents.intake.agent import run
    return await run(raw_input, submission_source)


async def _run_validation(case: CaseObject) -> CaseObject:
    from agents.validation.agent import run
    return await run(case)


async def _run_severity_impact(case: CaseObject) -> CaseObject:
    from agents.severity_impact.agent import run
    return await run(case)


async def _run_action(case: CaseObject) -> CaseObject:
    from agents.action.agent import run
    return await run(case)


async def _run_dispatch(case: CaseObject) -> CaseObject:
    from agents.dispatch.agent import run
    return await run(case)


# ── Safe stage runner ────────────────────────────────────────

async def _run_stage(
    stage_name: str,
    coro,
    case: CaseObject | None = None,
    raw_input: str = "",
    submission_source: str = "web_form",
    assigned_ngo_id: Optional[str] = None,
    timeout_sec: Optional[float] = None,
) -> CaseObject:
    """
    Safely execute one pipeline stage with timeout and fallback.
    On exception or timeout:
      - Appends to stage_errors
      - Applies safe default (Fail UP to PENDING_MANUAL if needed)
      - Appends trace and continues pipeline
      - NEVER drops a case or loses input
    """
    from backend.services import firebase_service

    if timeout_sec is None:
        timeout_sec = float(os.getenv("PIPELINE_STAGE_TIMEOUT_SEC", "30.0"))

    t0 = time.perf_counter()
    try:
        result = await asyncio.wait_for(coro, timeout=timeout_sec)
        elapsed = time.perf_counter() - t0
        logger.info(f"[Pipeline] {stage_name} completed in {elapsed:.2f}s. stage={result.pipeline_stage}")
        return result

    except asyncio.TimeoutError:
        error_msg = f"{stage_name} timed out after {timeout_sec}s"
        logger.error(f"[Pipeline] {error_msg}")
    except Exception as exc:
        error_msg = f"{stage_name} exception: {str(exc)}"
        logger.error(f"[Pipeline] {error_msg}", exc_info=True)

    # If we have an existing CaseObject, update it with fallback defaults
    if case is not None:
        case.stage_errors.append(error_msg)
        case.pipeline_stage = f"{stage_name.lower()}_error"

        # Fail UP logic per stage
        if stage_name == "ValidationAgent":
            case.validation_status = ValidationStatus.NEED_MORE_INFO
            case.validation_reasons.append("Validation stage failed or timed out — routed for manual review.")
            case.dispatch_status = DispatchStatus.PENDING_MANUAL
        elif stage_name == "SeverityImpactAgent":
            case.severity_score = None
            case.severity_level = None
            case.time_sensitivity = None
            case.key_insight = "Severity stage failed — routed for manual review."
            case.dispatch_status = DispatchStatus.PENDING_MANUAL
        elif stage_name == "ActionAgent":
            case.action_plan = "Manual review required: Action generation failed."
        elif stage_name == "DispatchAgent":
            case.dispatch_status = DispatchStatus.PENDING_MANUAL

        case.append_trace(TraceObject(
            agent=stage_name,
            timestamp=datetime.now(timezone.utc).isoformat(),
            action="STAGE_FALLBACK",
            reasoning=f"Safe default applied due to error: {error_msg}",
            tool_calls=[],
            output_summary=f"{stage_name} fallback applied. Status: {case.dispatch_status}.",
        ))
        try:
            await firebase_service.upsert_case(case.to_firestore_dict())
        except Exception as db_exc:
            logger.error(f"[Pipeline] Firestore upsert on stage error failed: {db_exc}")
        return case

    # If intake itself failed before producing any CaseObject:
    # Preserve raw input, submission_source, and assigned_ngo_id!
    emergency_case = CaseObject(
        case_id=str(uuid.uuid4()),
        description_original=raw_input,
        submission_source=submission_source,
        assigned_ngo_id=assigned_ngo_id,
        dispatch_status=DispatchStatus.PENDING_MANUAL,
        pipeline_stage="intake_error",
        stage_errors=[error_msg],
    )
    emergency_case.append_trace(TraceObject(
        agent=stage_name,
        timestamp=datetime.now(timezone.utc).isoformat(),
        action="INTAKE_ERROR",
        reasoning=f"Fatal error in intake: {error_msg}. Raw input preserved for manual review.",
        tool_calls=[],
        output_summary="Emergency CaseObject created with preserved raw input. Set to PENDING_MANUAL.",
    ))
    try:
        await firebase_service.upsert_case(emergency_case.to_firestore_dict())
    except Exception as db_exc:
        logger.error(f"[Pipeline] Firestore upsert for emergency case failed: {db_exc}")

    return emergency_case
