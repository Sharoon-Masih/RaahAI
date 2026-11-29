# backend/services/gemini_service.py
# ============================================================
# Gemini API Service — Wrapper for all agent LLM calls.
# Agents call run_agent_prompt(); this module handles:
#   - API initialization (singleton)
#   - System prompt loading
#   - JSON extraction + retry logic
#   - Error handling (never raises — always returns fallback)
#   - asyncio.Semaphore rate limiting (GEMINI_MAX_CONCURRENT env)
#   - Minimum call spacing (GEMINI_MIN_SPACING_SEC env)
#   - 429 / Retry-After handling
# ============================================================

from __future__ import annotations

import asyncio
import contextvars
import json
import logging
import os
import random
import re
import time
from typing import Any, Optional

import google.generativeai as genai

from backend.config import settings

logger = logging.getLogger(__name__)

_initialized = False
_last_gemini_call_time: float = 0.0

# ── Per-case Gemini request counter ──────────────────────────
_case_gemini_calls: contextvars.ContextVar[int] = contextvars.ContextVar(
    "case_gemini_calls", default=0
)


def reset_case_gemini_calls() -> None:
    """Reset the per-case Gemini API request counter."""
    _case_gemini_calls.set(0)


def increment_case_gemini_calls() -> int:
    """Increment and return the per-case Gemini API request counter."""
    val = _case_gemini_calls.get() + 1
    _case_gemini_calls.set(val)
    return val


def get_case_gemini_calls() -> int:
    """Return the number of Gemini API requests made for the current case."""
    return _case_gemini_calls.get()


# ── LLM_MODE & GEMINI_AGENTS configuration ──────────────────

def get_llm_mode() -> str:
    """Return 'live' or 'mock' (default 'live')."""
    mode = os.getenv("LLM_MODE", "live").strip().lower()
    return "mock" if mode == "mock" else "live"


def is_gemini_enabled_for(agent_key: str) -> bool:
    """
    Check if Gemini is enabled for the given agent key
    ('intake', 'validation', 'severity', 'action', 'dispatch').
    Controlled by GEMINI_AGENTS comma-separated env var.
    """
    raw = os.getenv("GEMINI_AGENTS", "intake,validation,severity,action,dispatch")
    enabled = {item.strip().lower() for item in raw.split(",") if item.strip()}
    return agent_key.strip().lower() in enabled


def get_call_timeout_sec() -> float:
    """Per-request Gemini timeout in seconds (env: GEMINI_CALL_TIMEOUT_SEC)."""
    return float(os.getenv("GEMINI_CALL_TIMEOUT_SEC", "10.0"))


def get_total_budget_sec() -> float:
    """
    Total Gemini budget per agent call including retries/backoff
    (env: GEMINI_TOTAL_BUDGET_SEC). Must be < PIPELINE_STAGE_TIMEOUT_SEC (30s).
    """
    return float(os.getenv("GEMINI_TOTAL_BUDGET_SEC", "22.0"))


# ── Process-lifetime memory of dead / exhausted models ───────
_dead_models: set[str] = set()

# Fast fallback model priority list (must exist in genai.list_models)
_MODEL_CANDIDATES = [
    "gemini-3.1-flash-lite",
    "gemini-2.5-flash-lite",
    "gemini-3.8-flash",
]

# ── Rate-limiting: semaphore + minimum spacing ──────────────
# GEMINI_MAX_CONCURRENT: max parallel Gemini calls (default 3)
# GEMINI_MIN_SPACING_SEC: minimum seconds between calls (default 0.5)
_gemini_semaphore: asyncio.Semaphore | None = None
_MIN_CALL_SPACING = float(os.getenv("GEMINI_MIN_SPACING_SEC", "0.5"))


def _is_retryable_error(exc: Exception) -> bool:
    """
    Return True only for transient errors: 429, 5xx, timeouts.
    Never retry non-retryable client errors: 400, 401, 403, 404.
    """
    if isinstance(exc, (asyncio.TimeoutError, TimeoutError)):
        return True

    exc_str = str(exc)
    # Non-retryable
    for non_retryable in ["400", "401", "403", "404", "NOT_FOUND", "PERMISSION_DENIED", "INVALID_ARGUMENT"]:
        if non_retryable in exc_str:
            return False

    # Retryable
    for retryable in ["429", "500", "502", "503", "504", "RESOURCE_EXHAUSTED", "UNAVAILABLE", "INTERNAL"]:
        if retryable in exc_str:
            return True

    return False


def _is_model_not_found(exc: Exception) -> bool:
    """Check if exception indicates model does not exist or was deprecated (404/NOT_FOUND)."""
    exc_str = str(exc)
    return "404" in exc_str or "NOT_FOUND" in exc_str or "no longer available" in exc_str


def _is_daily_quota_error(exc_str: str) -> bool:
    """
    Detect daily quota exhaustion (e.g. quotaId contains 'PerDay' or retry delay > 60s).
    We must NOT sleep or retry on the same model when daily quota is exhausted.
    """
    if "429" not in exc_str and "RESOURCE_EXHAUSTED" not in exc_str:
        return False
    if "perday" in exc_str.lower():
        return True
    retry_after = _parse_retry_after(exc_str, default=0.0)
    return retry_after > 60.0


def _get_semaphore() -> asyncio.Semaphore:
    """Return (or lazily create) the module-level semaphore."""
    global _gemini_semaphore
    if _gemini_semaphore is None:
        max_concurrent = int(os.getenv("GEMINI_MAX_CONCURRENT", "3"))
        _gemini_semaphore = asyncio.Semaphore(max_concurrent)
    return _gemini_semaphore


def record_gemini_call() -> None:
    """Record that a real Gemini API call was executed."""
    global _last_gemini_call_time
    _last_gemini_call_time = time.monotonic()


def time_since_last_gemini_call() -> float:
    """Return seconds elapsed since the last Gemini call, or a large number if none made."""
    if _last_gemini_call_time == 0.0:
        return 999.0
    return time.monotonic() - _last_gemini_call_time


async def _enforce_min_spacing() -> None:
    """Sleep only as long as needed to honour the minimum call spacing."""
    elapsed = time_since_last_gemini_call()
    if elapsed < _MIN_CALL_SPACING:
        await asyncio.sleep(_MIN_CALL_SPACING - elapsed)


def initialize_gemini() -> None:
    """Initialize Gemini API once at startup."""
    global _initialized
    if _initialized:
        return
    if not settings.GEMINI_API_KEY:
        logger.warning("GEMINI_API_KEY not set — Gemini calls will fail.")
        return
    genai.configure(api_key=settings.GEMINI_API_KEY)
    _initialized = True
    logger.info(f"Gemini initialized. Model: {settings.GEMINI_MODEL}")


def _extract_json(text: str) -> Optional[dict]:
    """
    Extract JSON from a Gemini response string.
    Handles:
      - Pure JSON response
      - JSON wrapped in ```json ... ``` blocks
      - JSON embedded in prose
    """
    # Strip markdown code fences
    text = text.strip()
    text = re.sub(r"^```(?:json)?\s*", "", text, flags=re.MULTILINE)
    text = re.sub(r"\s*```$", "", text, flags=re.MULTILINE)
    text = text.strip()

    # Try direct parse first
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        pass

    # Try to find JSON object in the text
    match = re.search(r"\{[\s\S]+\}", text)
    if match:
        try:
            return json.loads(match.group())
        except json.JSONDecodeError:
            pass

    return None


async def _generate_with_model(
    model_name: str,
    system_prompt: str,
    user_message: str,
    temperature: float,
    timeout_sec: float = 10.0,
) -> Optional[dict]:
    """
    Execute generate_content inside the semaphore, with minimum call spacing.
    Increments per-case Gemini call counter. Does NOT sleep on daily-quota 429s.
    """
    async with _get_semaphore():
        await _enforce_min_spacing()
        model = genai.GenerativeModel(
            model_name=model_name,
            system_instruction=system_prompt,
            generation_config=genai.GenerationConfig(
                temperature=temperature,
                response_mime_type="application/json",
            ),
        )
        record_gemini_call()
        increment_case_gemini_calls()
        response = await asyncio.wait_for(
            asyncio.to_thread(model.generate_content, user_message),
            timeout=timeout_sec,
        )

        raw_text = getattr(response, "text", "")
        return _extract_json(raw_text)


def _parse_retry_after(error_str: str, default: float = 10.0) -> float:
    """Extract the Retry-After / retryDelay seconds from a 429 error message."""
    match = re.search(
        r"(?:retry[_\s-]?(?:after|delay)|retry in)[:\s=]+[\"']?(\d+(?:\.\d+)?)s?",
        error_str,
        re.IGNORECASE,
    )
    if match:
        return float(match.group(1))
    return default


def _mock_agent_response(system_prompt: str, user_message: str) -> dict:
    """
    Return realistic deterministic JSON for any agent prompt when LLM_MODE=mock.
    Makes zero network calls.
    """
    prompt_lower = system_prompt.lower()
    msg_lower = user_message.lower()

    # 1. IntakeAgent
    if "intakeagent" in prompt_lower or "raw unstructured" in prompt_lower or "extract" in prompt_lower and "caseobject" in prompt_lower:
        phone_m = re.search(r"(\+?92[-\s]?3\d{2}[-\s]?\d{7}|03\d{2}[-\s]?\d{7})", user_message)
        phone = phone_m.group(1) if phone_m else None

        city = None
        for c in ("Karachi", "Lahore", "Islamabad", "Rawalpindi", "Peshawar", "Multan", "Quetta", "Faisalabad"):
            if c.lower() in msg_lower:
                city = c
                break
        if "gulshan" in msg_lower and not city:
            city = "Karachi"
        elif "johar town" in msg_lower and not city:
            city = "Lahore"

        name = None
        name_m = re.search(r"(?:mera naam|name[:\s]+)\s*([A-Za-z]+(?:\s+[A-Za-z]+)?)", user_message, re.IGNORECASE)
        if name_m:
            candidate = name_m.group(1).strip()
            # Stop at common trailing words like "hai"
            candidate = re.sub(r"\s+hai$", "", candidate, flags=re.IGNORECASE)
            name = candidate

        has_children = any(w in msg_lower for w in ("bachay", "bache", "children", "child", "beti", "beta"))
        medical_emergency = any(w in msg_lower for w in ("dialysis", "medical", "hospital", "emergency", "dawai", "bimaar", "surgery"))

        crisis_type = None
        if medical_emergency:
            crisis_type = "medical"
        elif any(w in msg_lower for w in ("khana", "rashan", "food", "bhook", "atta", "roti")):
            crisis_type = "food"
        elif any(w in msg_lower for w in ("flood", "sailab", "barish", "paani", "ghar doob")):
            crisis_type = "flood_relief"
        elif any(w in msg_lower for w in ("school", "fees", "taleem", "books", "parhai")):
            crisis_type = "education"
        elif any(w in msg_lower for w in ("kiraya", "rent", "cash", "paise", "qarz", "bijli")):
            crisis_type = "emergency_cash"

        fam_m = re.search(r"(?:family size[:\s]+|(\d+)\s+bachay)", msg_lower)
        family_size = 5 if "5" in msg_lower else (4 if has_children else 1)
        if fam_m and fam_m.group(1):
            family_size = int(fam_m.group(1))

        income = 0
        inc_m = re.search(r"income[:\s]*(?:rs\.?\s*)?(\d+)", msg_lower)
        if inc_m:
            income = int(inc_m.group(1))

        lang = "roman_urdu" if any(w in msg_lower for w in ("mera", "naam", "khana", "bachay", "rehte")) else "english"

        if crisis_type == "food":
            desc_en = f"{name or 'Applicant'} in {city or 'unknown location'} urgently needs food rations for family."
        elif crisis_type == "medical":
            desc_en = f"{name or 'Applicant'} in {city or 'unknown location'} has an urgent medical emergency requiring assistance."
        elif crisis_type == "flood_relief":
            desc_en = f"{name or 'Applicant'} in {city or 'unknown location'} requires emergency flood relief."
        elif crisis_type == "education":
            desc_en = f"{name or 'Applicant'} in {city or 'unknown location'} needs education fee/supply support."
        elif crisis_type == "emergency_cash":
            desc_en = f"{name or 'Applicant'} in {city or 'unknown location'} needs emergency cash assistance."
        else:
            desc_en = f"Unclear or minimal request: {user_message[:120]}"

        return {
            "applicant_name": name,
            "phone": phone,
            "location_normalized": city,
            "crisis_type": crisis_type,
            "family_size": family_size,
            "income_monthly": income,
            "has_children": has_children,
            "medical_emergency": medical_emergency,
            "language_detected": lang,
            "description_en": desc_en,
            "pipeline_stage": "INTAKE_COMPLETE",
            "dispatch_status": "PENDING",
            "agent_trace": [{
                "agent": "IntakeAgent",
                "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                "action": "MOCK_INTAKE_PARSED",
                "reasoning": "Parsed via deterministic LLM_MODE=mock.",
                "tool_calls": ["llm_mock"],
                "output_summary": f"crisis={crisis_type}, city={city}",
            }],
        }

    # 2. ValidationAgent
    if "validationagent" in prompt_lower or "validate this welfare" in prompt_lower:
        has_none_crisis = "crisis_type: none" in msg_lower
        has_none_loc = "location_normalized: none" in msg_lower
        if has_none_crisis or has_none_loc:
            return {
                "validation_status": "NEED_MORE_INFO",
                "validation_reasons": ["Missing crisis type or location — requires human review."],
                "fraud_signals": [],
                "consistency_notes": ["Mock validation flagged incomplete fields."],
            }
        return {
            "validation_status": "VALID",
            "validation_reasons": ["Applicant details and crisis description are consistent."],
            "fraud_signals": [],
            "consistency_notes": ["Mock validation passed."],
        }

    # 3. SeverityImpactAgent
    if "severityimpactagent" in prompt_lower or "score this welfare case" in prompt_lower:
        is_med = "medical emergency: true" in msg_lower
        is_food = "crisis type: food" in msg_lower
        has_kids = "has children: true" in msg_lower
        zero_inc = "monthly income (pkr): 0" in msg_lower
        score = 6.0
        if is_med:
            score += 3.0
        if is_food:
            score += 2.0
        if has_kids:
            score += 1.5
        if zero_inc:
            score += 1.5
        score = min(10.0, score)
        level = "CRITICAL" if score >= 8.0 else ("HIGH" if score >= 6.0 else "MEDIUM")
        ts = "IMMEDIATE" if score >= 8.0 else ("TODAY" if score >= 6.0 else "THIS_WEEK")
        return {
            "severity_score": score,
            "severity_level": level,
            "scoring_breakdown": {"mock_score": score},
            "key_insight": f"Mock severity assessment: {level} ({score}/10).",
            "compound_crisis_detected": is_med and zero_inc,
            "time_sensitivity": ts,
            "delay_consequence": "Delay could worsen family hardship.",
            "location_risk_factor": "urban_low_income",
        }

    # 4. ActionAgent
    if "actionagent" in prompt_lower or "generate action plan" in prompt_lower:
        return {
            "action_plan": "1. Verify family location via phone.\n2. Dispatch emergency relief package within 4 hours.",
            "resource_request": "Emergency ration / medical aid kit matching crisis type.",
            "volunteer_profile_request": "Local field volunteer in applicant city.",
        }

    # 5. DispatchAgent
    if "dispatchagent" in prompt_lower or "ticket id to use:" in prompt_lower:
        vol_m = re.search(r"Selected volunteer:\s*(.+)", user_message)
        vol_name = vol_m.group(1).strip() if vol_m else "NONE"
        tkt_m = re.search(r"Ticket ID to use:\s*(.+)", user_message)
        tkt_id = tkt_m.group(1).strip() if tkt_m else "TKT-MOCK"
        dispatched = vol_name != "NONE"
        return {
            "ticket_id": tkt_id,
            "volunteer_name": vol_name if dispatched else "NO_VOLUNTEER_FOUND",
            "sms_draft": (
                f"Assalam o Alaikum! Aapka case ({tkt_id}) manzoor ho gaya hai. "
                f"Volunteer {vol_name} jald rabta karenge. RaahAI."
            )[:160],
            "volunteer_instruction": f"Assist applicant for ticket {tkt_id}.",
            "dispatch_status": "DISPATCHED" if dispatched else "PENDING_MANUAL",
            "reasoning": "Mock dispatch assigned selected volunteer.",
        }

    return {"status": "ok"}


async def run_agent_prompt(
    system_prompt: str,
    user_message: str,
    temperature: float = 0.2,
    max_retries: int = 2,
    model_name: Optional[str] = None,
    timeout_sec: Optional[float] = None,
) -> Optional[dict]:
    """
    Send a prompt to Gemini and return parsed JSON response.
    - Respects LLM_MODE=mock (deterministic mock JSON, no network).
    - Never retries non-retryable errors (400, 401, 403, 404).
    - On 429 with PerDay quota or retry delay > 60s: NO sleep/retry, marks model
      exhausted for process lifetime, fails over once, then deterministic fallback.
    - Retries timeouts on the same model at most once.
    - Enforces GEMINI_TOTAL_BUDGET_SEC (< PIPELINE_STAGE_TIMEOUT_SEC).
    """
    if get_llm_mode() == "mock":
        return _mock_agent_response(system_prompt, user_message)

    if not _initialized:
        initialize_gemini()

    call_timeout = timeout_sec if timeout_sec is not None else get_call_timeout_sec()
    total_budget = get_total_budget_sec()
    start_ts = time.monotonic()

    requested_model = model_name or settings.GEMINI_MODEL

    # Build ordered list of candidate models, excluding known dead/exhausted models
    candidates = []
    if requested_model not in _dead_models:
        candidates.append(requested_model)
    for m in _MODEL_CANDIDATES:
        if m not in candidates and m not in _dead_models:
            candidates.append(m)

    if not candidates:
        logger.error("[GeminiService] All Gemini candidate models are dead/exhausted. Using deterministic fallback.")
        return None

    for model_idx, target_model in enumerate(candidates):
        is_primary = (model_idx == 0)
        retries_allowed = max_retries if is_primary else 0
        timeout_retries_used = 0

        for attempt in range(1, retries_allowed + 2):
            elapsed = time.monotonic() - start_ts
            remaining_budget = total_budget - elapsed
            if remaining_budget <= 0.5:
                logger.warning(f"[GeminiService] Total budget ({total_budget}s) exhausted. Returning None.")
                return None

            effective_timeout = min(call_timeout, remaining_budget)
            try:
                parsed = await _generate_with_model(
                    model_name=target_model,
                    system_prompt=system_prompt,
                    user_message=user_message,
                    temperature=temperature,
                    timeout_sec=effective_timeout,
                )
                if parsed is not None:
                    return parsed
                logger.warning(f"Gemini {target_model} returned non-JSON on attempt {attempt}.")
            except asyncio.TimeoutError:
                logger.warning(f"Gemini {target_model} timed out after {effective_timeout:.1f}s on attempt {attempt}.")
                timeout_retries_used += 1
                # Do not retry timeouts on the same model more than once
                if timeout_retries_used > 1:
                    logger.warning(f"[GeminiService] Timeout retry limit (1) reached for {target_model}. Failing over.")
                    break
            except Exception as exc:
                exc_str = str(exc)
                if _is_model_not_found(exc):
                    _dead_models.add(target_model)
                    logger.error(
                        f"[GeminiService] Model {target_model} not found/deprecated (404). "
                        f"Added to dead models. Failing over immediately."
                    )
                    break

                if _is_daily_quota_error(exc_str):
                    _dead_models.add(target_model)
                    logger.error(
                        f"[GeminiService] Daily quota exhausted for {target_model} (429 PerDay / >60s). "
                        f"Marked exhausted; failing over immediately without sleeping."
                    )
                    break

                if not _is_retryable_error(exc):
                    logger.error(f"[GeminiService] Non-retryable error on {target_model}: {exc}. Aborting model attempts.")
                    break

                # Short per-minute 429 or 5xx: sleep only if within budget
                logger.warning(f"[GeminiService] Retryable error on {target_model} attempt {attempt}: {exc}")
                if "429" in exc_str or "RESOURCE_EXHAUSTED" in exc_str:
                    retry_after = _parse_retry_after(exc_str, default=2.0)
                    remaining_after_err = total_budget - (time.monotonic() - start_ts)
                    if retry_after > remaining_after_err - 1.0:
                        logger.warning(
                            f"[GeminiService] 429 retry_after={retry_after}s exceeds remaining budget "
                            f"({remaining_after_err:.1f}s). Failing over."
                        )
                        break
                    await asyncio.sleep(retry_after)
                    continue

            if attempt <= retries_allowed:
                backoff = (0.5 * (2 ** (attempt - 1))) + random.uniform(0.1, 0.4)
                remaining_after_err = total_budget - (time.monotonic() - start_ts)
                if backoff >= remaining_after_err - 0.5:
                    logger.warning("[GeminiService] Backoff exceeds remaining budget. Returning None.")
                    return None
                await asyncio.sleep(backoff)

        # Fail over at most once to the next candidate model
        if model_idx >= 1:
            logger.warning("[GeminiService] Secondary model also failed. Going straight to deterministic fallback.")
            break
        if model_idx + 1 < len(candidates):
            logger.info(f"[GeminiService] Failing over from {target_model} to {candidates[model_idx + 1]}...")

    logger.error("All Gemini model attempts failed for prompt. Returning None.")
    return None


async def run_intake_agent(raw_input: str) -> Optional[dict]:
    """
    Run the Intake Agent with the canonical system prompt.
    Returns a CaseObject dict or None on total failure.
    """
    # Import here to avoid circular deps
    from agents.intake.prompt import INTAKE_AGENT_SYSTEM_PROMPT

    return await run_agent_prompt(
        system_prompt=INTAKE_AGENT_SYSTEM_PROMPT,
        user_message=raw_input,
        temperature=0.1,  # Very low — deterministic extraction
        model_name="gemini-3.1-flash-lite",
    )
