# backend/src/ai_pipeline/gemini_client.py
# ============================================================
# Gemini API Wrapper for all 5 RaahAI pipeline agents.
# Supports LLM_MODE=mock (zero network) and LLM_MODE=live,
# per-agent GEMINI_AGENTS toggle, semaphore rate limiting,
# daily-quota failover, and per-case call counting.
# ============================================================

from __future__ import annotations

import asyncio
import contextvars
import json
import logging
import random
import re
import time
from typing import Optional

import google.generativeai as genai

from backend.src.common.config import settings

logger = logging.getLogger(__name__)

_initialized = False
_last_gemini_call_time: float = 0.0
_dead_models: set[str] = set()
_gemini_semaphore: asyncio.Semaphore | None = None

_MODEL_CANDIDATES = [
    "gemini-3.1-flash-lite",
    "gemini-3.5-flash-lite",
]

_case_gemini_calls: contextvars.ContextVar[int] = contextvars.ContextVar(
    "case_gemini_calls", default=0
)


def reset_case_gemini_calls() -> None:
    _case_gemini_calls.set(0)


def increment_case_gemini_calls() -> int:
    val = _case_gemini_calls.get() + 1
    _case_gemini_calls.set(val)
    return val


def get_case_gemini_calls() -> int:
    return _case_gemini_calls.get()


def get_llm_mode() -> str:
    return "mock" if settings.LLM_MODE.strip().lower() == "mock" else "live"


def is_gemini_enabled_for(agent_key: str) -> bool:
    enabled = {item.strip().lower() for item in settings.GEMINI_AGENTS.split(",") if item.strip()}
    return agent_key.strip().lower() in enabled


def _get_semaphore() -> asyncio.Semaphore:
    global _gemini_semaphore
    if _gemini_semaphore is None:
        _gemini_semaphore = asyncio.Semaphore(max(1, settings.GEMINI_MAX_CONCURRENT))
    return _gemini_semaphore


def time_since_last_gemini_call() -> float:
    if _last_gemini_call_time == 0.0:
        return 999.0
    return time.monotonic() - _last_gemini_call_time


def record_gemini_call() -> None:
    global _last_gemini_call_time
    _last_gemini_call_time = time.monotonic()


async def _enforce_min_spacing() -> None:
    elapsed = time_since_last_gemini_call()
    if elapsed < settings.GEMINI_MIN_SPACING_SEC:
        await asyncio.sleep(settings.GEMINI_MIN_SPACING_SEC - elapsed)


def initialize_gemini() -> None:
    global _initialized
    if _initialized:
        return
    if not settings.GEMINI_API_KEY:
        logger.warning("[Gemini] GEMINI_API_KEY not set — live Gemini calls will fall back.")
        return
    genai.configure(api_key=settings.GEMINI_API_KEY)
    _initialized = True
    logger.info("[Gemini] Initialized with model=%s", settings.GEMINI_MODEL)


def _extract_json(text: str) -> Optional[dict]:
    text = text.strip()
    text = re.sub(r"^```(?:json)?\s*", "", text, flags=re.MULTILINE)
    text = re.sub(r"\s*```$", "", text, flags=re.MULTILINE)
    text = text.strip()

    try:
        return json.loads(text)
    except json.JSONDecodeError:
        pass

    match = re.search(r"\{[\s\S]+\}", text)
    if match:
        try:
            return json.loads(match.group())
        except json.JSONDecodeError:
            pass
    return None


def _parse_retry_after(error_str: str, default: float = 10.0) -> float:
    match = re.search(
        r"(?:retry[_\s-]?(?:after|delay)|retry in)[:\s=]+[\"']?(\d+(?:\.\d+)?)s?",
        error_str,
        re.IGNORECASE,
    )
    return float(match.group(1)) if match else default


def _is_model_not_found(exc: Exception) -> bool:
    exc_str = str(exc)
    return "404" in exc_str or "NOT_FOUND" in exc_str or "no longer available" in exc_str


def _is_daily_quota_error(exc_str: str) -> bool:
    if "429" not in exc_str and "RESOURCE_EXHAUSTED" not in exc_str:
        return False
    if "perday" in exc_str.lower():
        return True
    return _parse_retry_after(exc_str, default=0.0) > 60.0


def _is_retryable_error(exc: Exception) -> bool:
    if isinstance(exc, (asyncio.TimeoutError, TimeoutError)):
        return True
    exc_str = str(exc)
    for non_retryable in ("400", "401", "403", "404", "NOT_FOUND", "PERMISSION_DENIED", "INVALID_ARGUMENT"):
        if non_retryable in exc_str:
            return False
    for retryable in ("429", "500", "502", "503", "504", "RESOURCE_EXHAUSTED", "UNAVAILABLE", "INTERNAL"):
        if retryable in exc_str:
            return True
    return False


async def _generate_with_model(
    model_name: str,
    system_prompt: str,
    user_message: str,
    temperature: float,
    timeout_sec: float,
) -> Optional[dict]:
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


def _mock_agent_response(system_prompt: str, user_message: str) -> dict:
    """Deterministic zero-network mock parser/scorer for LLM_MODE=mock and tests."""
    prompt_lower = system_prompt.lower()
    msg_lower = user_message.lower()

    # 1. IntakeAgent
    if "intakeagent" in prompt_lower or "raw unstructured" in prompt_lower or ("extract" in prompt_lower and "caseobject" in prompt_lower):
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
            candidate = re.sub(r"\s+hai$", "", name_m.group(1).strip(), flags=re.IGNORECASE)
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
        elif any(w in msg_lower for w in ("shelter", "chhat", "tent", "khaima", "beghar", "ghar jal", "fire")):
            crisis_type = "shelter"
        elif any(w in msg_lower for w in ("school", "fees", "taleem", "books", "parhai")):
            crisis_type = "education"
        elif any(w in msg_lower for w in ("kiraya", "rent", "cash", "paise", "qarz", "bijli")):
            crisis_type = "emergency_cash"
        elif any(w in msg_lower for w in ("other", "widow", "orphan", "yateem", "bewa")):
            crisis_type = "other"

        fam_m = re.search(r"(?:family[_\s]?size[:\s]+|(\d+)\s+bachay)", msg_lower)
        family_size = 4 if has_children else 1
        if fam_m and fam_m.group(1):
            family_size = int(fam_m.group(1))
        else:
            fam_explicit = re.search(r"family[_\s]?size[:\s]+(\d+)", msg_lower)
            if fam_explicit:
                family_size = int(fam_explicit.group(1))

        income = 0
        inc_m = re.search(r"income[:\s]*(?:rs\.?\s*)?(\d+)", msg_lower)
        if inc_m:
            income = int(inc_m.group(1))

        lang = "roman_urdu" if any(w in msg_lower for w in ("mera", "naam", "khana", "bachay", "rehte", "madad")) else "english"
        desc_en = f"{name or 'Applicant'} in {city or 'unknown location'} requests {crisis_type or 'unspecified'} assistance."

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
        missing = []
        if "crisis_type: none" in msg_lower:
            missing.append("crisis_type is missing or unclear")
        if "location_normalized: none" in msg_lower:
            missing.append("location is missing or unrecognizable")
        if "phone: none" in msg_lower and "applicant_name: none" in msg_lower:
            missing.append("contact phone and applicant name are missing")
        if missing:
            return {
                "validation_status": "NEED_MORE_INFO",
                "validation_reasons": missing,
                "fraud_signals": [],
                "consistency_notes": ["Mock validation flagged incomplete fields."],
            }
        return {
            "validation_status": "VALID",
            "validation_reasons": ["Applicant details and crisis description are complete and consistent."],
            "fraud_signals": [],
            "consistency_notes": ["Mock validation passed."],
        }

    # 3. SeverityImpactAgent
    if "severityimpactagent" in prompt_lower or "score this welfare case" in prompt_lower:
        is_med = "medical emergency: true" in msg_lower
        is_food = "crisis type: food" in msg_lower
        has_kids = "has children: true" in msg_lower
        zero_inc = "monthly income (pkr): 0" in msg_lower
        score = 5.5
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
            "action_plan": "1. Verify family location via phone.\n2. Prepare emergency relief package for dispatch.",
            "resource_request": "Emergency ration / medical aid kit matching crisis type.",
            "volunteer_profile_request": "Local field volunteer in applicant city.",
        }

    # 5. DispatchAgent (Recommendation mode)
    if "dispatchagent" in prompt_lower or "ticket id to use:" in prompt_lower:
        vol_m = re.search(r"Selected volunteer:\s*(.+)", user_message)
        vol_name = vol_m.group(1).strip() if vol_m else "NONE"
        tkt_m = re.search(r"Ticket ID to use:\s*(.+)", user_message)
        tkt_id = tkt_m.group(1).strip() if tkt_m else "TKT-MOCK"
        has_vol = vol_name != "NONE"
        return {
            "ticket_id": tkt_id,
            "volunteer_name": vol_name if has_vol else "NO_VOLUNTEER_FOUND",
            "sms_draft": (
                f"Assalam o Alaikum! Aapki application ({tkt_id}) manzoor ho gayi hai. "
                f"Volunteer {vol_name} jald rabta karenge. RaahAI."
            )[:160],
            "volunteer_instruction": f"Assist applicant for ticket {tkt_id}.",
            "dispatch_status": "DISPATCHED" if has_vol else "PENDING_MANUAL",
            "reasoning": "Mock recommendation matched available volunteer.",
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
    if get_llm_mode() == "mock":
        return _mock_agent_response(system_prompt, user_message)

    if not _initialized:
        initialize_gemini()

    if not settings.GEMINI_API_KEY:
        return None

    call_timeout = timeout_sec if timeout_sec is not None else settings.GEMINI_CALL_TIMEOUT_SEC
    total_budget = settings.GEMINI_TOTAL_BUDGET_SEC
    start_ts = time.monotonic()

    requested_model = model_name or settings.GEMINI_MODEL
    candidates = [m for m in [requested_model, *_MODEL_CANDIDATES] if m not in _dead_models]
    # Deduplicate preserving order
    candidates = list(dict.fromkeys(candidates))

    if not candidates:
        return None

    for model_idx, target_model in enumerate(candidates):
        is_primary = model_idx == 0
        retries_allowed = max_retries if is_primary else 0
        timeout_retries_used = 0

        for attempt in range(1, retries_allowed + 2):
            remaining_budget = total_budget - (time.monotonic() - start_ts)
            if remaining_budget <= 0.5:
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
            except asyncio.TimeoutError:
                timeout_retries_used += 1
                if timeout_retries_used > 1:
                    break
            except Exception as exc:
                exc_str = str(exc)
                if _is_model_not_found(exc) or _is_daily_quota_error(exc_str):
                    _dead_models.add(target_model)
                    break
                if not _is_retryable_error(exc):
                    break
                if "429" in exc_str or "RESOURCE_EXHAUSTED" in exc_str:
                    retry_after = _parse_retry_after(exc_str, default=2.0)
                    remaining_after = total_budget - (time.monotonic() - start_ts)
                    if retry_after > remaining_after - 1.0:
                        break
                    await asyncio.sleep(retry_after)
                    continue

            if attempt <= retries_allowed:
                backoff = (0.5 * (2 ** (attempt - 1))) + random.uniform(0.1, 0.4)
                if backoff >= (total_budget - (time.monotonic() - start_ts)) - 0.5:
                    return None
                await asyncio.sleep(backoff)

        if model_idx >= 1:
            break

    return None


async def run_intake_agent(raw_input: str) -> Optional[dict]:
    from backend.src.ai_pipeline.agents.intake.prompt import INTAKE_AGENT_SYSTEM_PROMPT

    return await run_agent_prompt(
        system_prompt=INTAKE_AGENT_SYSTEM_PROMPT,
        user_message=raw_input,
        temperature=0.1,
        model_name=settings.GEMINI_MODEL,
    )
