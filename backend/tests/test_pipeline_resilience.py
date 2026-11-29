# backend/tests/test_pipeline_resilience.py
# ============================================================
# Comprehensive resilience, correctness, and fallback test suite
# Mocks Gemini, Firestore, Sheets (no real network calls).
# All backoff/sleep is patched — suite should run in < 10s.
# ============================================================

from __future__ import annotations

import asyncio
import io
import json
import pytest
from unittest.mock import AsyncMock, patch, MagicMock
from fastapi.testclient import TestClient

from backend.main import app
from backend.services import firebase_service, gemini_service
from backend.services.pipeline import run_pipeline, _DEDUP_CACHE
from shared.schemas import (
    CaseObject,
    CrisisType,
    DispatchStatus,
    SeverityLevel,
    TimeSensitivity,
    ValidationStatus,
)


# ── Global sleep/backoff and network mock patch ──────────────
# 1. Patch asyncio.sleep so backoff and rate-limiting don't wait.
# 2. Patch _generate_with_model so NO unmocked real Gemini API calls happen.

@pytest.fixture(autouse=True)
def patch_sleeps():
    """Patch asyncio.sleep and mock real Gemini network calls by default."""

    async def instant_sleep(_delay):
        pass  # zero delay in tests

    async def fake_generate_with_model(model_name, system_prompt, user_message, temperature, timeout_sec=15.0):
        # Default mock responses by prompt contents to prevent real network calls
        if "ValidationAgent" in system_prompt or "validation" in system_prompt.lower():
            return {"validation_status": "VALID", "validation_reasons": [], "fraud_signals": []}
        if "SeverityImpactAgent" in system_prompt or "severity" in system_prompt.lower():
            return {"severity_score": 7.5, "severity_level": "HIGH", "time_sensitivity": "TODAY", "key_insight": "Urgent case"}
        if "ActionAgent" in system_prompt or "action" in system_prompt.lower():
            return {"action_plan": "Provide emergency aid", "resource_request": "Basic rations"}
        if "DispatchAgent" in system_prompt or "dispatch" in system_prompt.lower():
            return {"dispatch_status": "DISPATCHED", "volunteer_name": "Tariq Karachi", "ticket_id": "TKT-001"}
        if "IntakeAgent" in system_prompt or "intake" in system_prompt.lower():
            return {
                "applicant_name": "Default Applicant",
                "phone": "+92-300-1234567",
                "location_normalized": "Karachi",
                "crisis_type": "food",
                "family_size": 3,
                "income_monthly": 0,
                "description_en": "Default description",
            }
        return {}

    with patch("backend.services.gemini_service.asyncio.sleep", side_effect=instant_sleep), \
         patch("backend.services.pipeline.asyncio.sleep", side_effect=instant_sleep), \
         patch("backend.services.gemini_service.time_since_last_gemini_call", return_value=999.0), \
         patch("backend.services.gemini_service._generate_with_model", side_effect=fake_generate_with_model):
        yield


@pytest.fixture(autouse=True)
def clear_dedup_cache():
    _DEDUP_CACHE.clear()
    yield
    _DEDUP_CACHE.clear()


@pytest.fixture
def mock_db():
    """In-memory Firestore mock."""
    store = {
        "cases": {},
        "dispatch_logs": {},
        "volunteers": [
            {
                "volunteer_id": "vol-khi-01",
                "name": "Tariq Karachi",
                "location": "Gulshan, Karachi",
                "is_available": True,
            },
            {
                "volunteer_id": "vol-lhr-02",
                "name": "Bilal Lahore",
                "location": "Model Town, Lahore",
                "is_available": True,
            },
        ],
    }

    async def fake_upsert_case(case_dict):
        cid = case_dict["case_id"]
        if cid in store["cases"]:
            store["cases"][cid].update(case_dict)
        else:
            store["cases"][cid] = dict(case_dict)
        return cid

    async def fake_write_case(case_dict):
        return await fake_upsert_case(case_dict)

    async def fake_get_case(case_id):
        return store["cases"].get(case_id)

    async def fake_update_case_fields(case_id, fields):
        if case_id in store["cases"]:
            store["cases"][case_id].update(fields)
        else:
            store["cases"][case_id] = dict(fields)

    async def fake_get_available_volunteers():
        return [v for v in store["volunteers"] if v.get("is_available")]

    async def fake_write_dispatch_log(ticket_id, log_dict):
        store["dispatch_logs"][ticket_id] = dict(log_dict)

    async def fake_find_by_dedup(dedup_hash):
        for c in store["cases"].values():
            if c.get("dedup_hash") == dedup_hash:
                return c
        return None

    with patch("backend.services.firebase_service.upsert_case", side_effect=fake_upsert_case), \
         patch("backend.services.firebase_service.write_case", side_effect=fake_write_case), \
         patch("backend.services.firebase_service.get_case", side_effect=fake_get_case), \
         patch("backend.services.firebase_service.update_case_fields", side_effect=fake_update_case_fields), \
         patch("backend.services.firebase_service.get_available_volunteers", side_effect=fake_get_available_volunteers), \
         patch("backend.services.firebase_service.write_dispatch_log", side_effect=fake_write_dispatch_log), \
         patch("backend.services.firebase_service.find_case_by_dedup_hash", side_effect=fake_find_by_dedup):
        yield store


@pytest.fixture
def mock_sheets():
    """Mock Sheets MCP router call."""
    calls = []

    async def fake_route(server, tool, payload):
        calls.append((server, tool, payload))
        return {"status": "ok"}

    with patch("backend.services.mcp_router.mcp_router.route", side_effect=fake_route):
        yield calls


# ── TEST 1: Happy Path Roman Urdu Food Case ─────────────────────────

@pytest.mark.asyncio
async def test_happy_path_roman_urdu_food(mock_db, mock_sheets):
    """Roman Urdu food case -> CRITICAL, DISPATCHED, ticket created, stored in Firestore."""
    raw_input = "Mera naam Fatima hai. Hum Karachi mein rehte hain. 4 bachay hain, 2 din se khana nahi mila. 03001234567"

    intake_resp = {
        "applicant_name": "Fatima",
        "phone": "+92-300-1234567",
        "location_normalized": "Karachi",
        "crisis_type": "food",
        "family_size": 5,
        "income_monthly": 0,
        "has_children": True,
        "medical_emergency": False,
        "language_detected": "roman_urdu",
        "description_en": "My name is Fatima. We live in Karachi. 4 children, no food for 2 days.",
    }

    validation_resp = {
        "validation_status": "VALID",
        "validation_reasons": ["Valid contact and plausible urgent crisis"],
        "fraud_signals": [],
    }

    severity_resp = {
        "severity_score": 9.5,
        "severity_level": "CRITICAL",
        "time_sensitivity": "IMMEDIATE",
        "key_insight": "Family with 4 children facing acute hunger.",
        "delay_consequence": "Severe malnutrition risk.",
    }

    action_resp = {
        "action_plan": "1. Immediate emergency food ration dispatch.",
        "resource_request": "Emergency ration pack (flour, rice, oil, pulses).",
        "volunteer_profile_request": "Karachi-based volunteer with transport.",
    }

    dispatch_resp = {
        "ticket_id": "TKT-12345-FATIMA",
        "volunteer_id": "vol-khi-01",
        "volunteer_name": "Tariq Karachi",
        "sms_draft": "Assalam o Alaikum! Aapki food application accept ho gayi hai. Volunteer Tariq Karachi rabta karein gay.",
        "volunteer_instruction": "Deliver ration pack immediately.",
        "dispatch_status": "DISPATCHED",
        "reasoning": "Immediate hunger crisis matched to local Karachi volunteer.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "SeverityImpactAgent" in system_prompt:
            return severity_resp
        if "ValidationAgent" in system_prompt:
            return validation_resp
        if "ActionAgent" in system_prompt:
            return action_resp
        if "DispatchAgent" in system_prompt:
            return dispatch_resp
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case = await run_pipeline(raw_input=raw_input, submission_source="flutter_app")

    # Core assertions — do not weaken these
    assert case.applicant_name == "Fatima"
    assert case.severity_level == SeverityLevel.CRITICAL
    assert case.dispatch_status == DispatchStatus.DISPATCHED
    assert case.volunteer_assigned == "Tariq Karachi"
    assert case.ticket_id.startswith("TKT-")
    assert case.case_id in mock_db["cases"]
    assert mock_db["cases"][case.case_id]["dispatch_status"] == "DISPATCHED"


# ── TEST 2: Agent Fallbacks (Valid/Invalid/Raises/Times Out) ────────

@pytest.mark.asyncio
async def test_validation_fallback_defaults_to_need_more_info(mock_db, mock_sheets):
    """When Gemini validation fails (returns None), validation defaults to NEED_MORE_INFO and routes PENDING_MANUAL."""
    intake_resp = {
        "applicant_name": "Zahid",
        "phone": "+92-321-1122334",
        "location_normalized": "Lahore",
        "crisis_type": "medical",
        "family_size": 2,
        "income_monthly": 10000,
        "has_children": False,
        "medical_emergency": True,
        "language_detected": "urdu",
        "description_en": "Needs urgent medicine.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        # Validation returns None
        if "Validation" in system_prompt or "validation" in system_prompt:
            return None
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case = await run_pipeline(raw_input="Zahid Lahore medicine needed")

    assert case.validation_status == ValidationStatus.NEED_MORE_INFO
    # Fail UP: unvalidated case must NOT be silently DISPATCHED; Dispatch routes to needs_review as PENDING_MANUAL
    assert case.dispatch_status == DispatchStatus.PENDING_MANUAL
    assert case.volunteer_assigned is None


@pytest.mark.asyncio
async def test_severity_deterministic_fallback_when_gemini_fails(mock_db, mock_sheets):
    """When Gemini severity fails, deterministic scoring rules kick in."""
    intake_resp = {
        "applicant_name": "Ali",
        "phone": "+92-300-9988776",
        "location_normalized": "Multan",
        "crisis_type": "flood_relief",
        "family_size": 8,
        "income_monthly": 0,
        "has_children": True,
        "medical_emergency": True,
        "language_detected": "english",
        "description_en": "Flood hit home, no food or shelter.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return None  # Triggers deterministic fallback
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Emergency flood response kit."}
        if "DispatchAgent" in system_prompt:
            return {"dispatch_status": "DISPATCHED", "volunteer_name": "Local Volunteer"}
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case = await run_pipeline(raw_input="Ali flood relief Multan")

    assert case.severity_score is not None
    # Base 6.5 + Zero income 2.5 + Medical 2.5 + Children 1.5 + Large family 1.5 = 14.0 -> capped at 10.0
    assert case.severity_score == 10.0
    assert case.severity_level == SeverityLevel.CRITICAL
    assert case.time_sensitivity == TimeSensitivity.IMMEDIATE


@pytest.mark.asyncio
async def test_severity_throws_handled_as_pending_manual(mock_db, mock_sheets):
    """If Severity agent throws an unhandled exception, case is marked PENDING_MANUAL and NOT in low_priority."""
    intake_resp = {
        "applicant_name": "Sana",
        "phone": "+92-333-1234567",
        "location_normalized": "Karachi",
        "crisis_type": "medical",
        "family_size": 3,
        "income_monthly": 5000,
        "has_children": True,
        "medical_emergency": True,
        "language_detected": "english",
        "description_en": "Needs urgent hospital help.",
    }

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("agents.validation.agent.run", return_value=CaseObject(
             case_id="case-123",
             applicant_name="Sana",
             phone="+92-333-1234567",
             location_normalized="Karachi",
             crisis_type="medical",
             validation_status=ValidationStatus.VALID,
             dispatch_status=DispatchStatus.PROCESSING,
         )), \
         patch("agents.severity_impact.agent.run", side_effect=RuntimeError("AI model crashed")):
        case = await run_pipeline(raw_input="Sana hospital emergency")

    # Pipeline continued
    assert len(case.stage_errors) > 0
    assert "SeverityImpactAgent" in case.stage_errors[0]
    # Fail UP: unscored case must be PENDING_MANUAL, never DISPATCHED
    assert case.dispatch_status == DispatchStatus.PENDING_MANUAL
    assert case.volunteer_assigned is None


# ── TEST 3: Intake Throws -> Raw Input Preserved ────────────────────

@pytest.mark.asyncio
async def test_intake_throws_preserves_raw_input(mock_db, mock_sheets):
    """If Intake throws an exception, emergency case preserves raw input, submission_source, and assigned_ngo_id."""
    raw_text = "Important plea for help with lots of raw text and details: 03123456789"
    ngo_id = "ngo-uuid-saylani"

    with patch("agents.intake.agent.run", side_effect=Exception("Catastrophic intake crash")):
        case = await run_pipeline(
            raw_input=raw_text,
            submission_source="staff_entry",
            assigned_ngo_id=ngo_id,
        )

    assert case.description_original == raw_text
    assert case.submission_source == "staff_entry"
    assert case.assigned_ngo_id == ngo_id
    assert case.dispatch_status == DispatchStatus.PENDING_MANUAL
    assert case.case_id in mock_db["cases"]
    assert mock_db["cases"][case.case_id]["description_original"] == raw_text


# ── TEST 4: Regressions & Volunteer Matching ────────────────────────

@pytest.mark.asyncio
async def test_volunteer_location_matching_and_fallback(mock_db, mock_sheets):
    """Volunteer matching reads 'location' field; if no area match, assigns first available with trace note."""
    from agents.dispatch.agent import _select_volunteer

    volunteers = [
        {"volunteer_id": "v1", "name": "Gulshan Vol", "location": "Gulshan, Karachi"},
        {"volunteer_id": "v2", "name": "Lahore Vol", "location": "DHA, Lahore"},
    ]

    # Karachi match
    v_match, matched = _select_volunteer(volunteers, "Gulshan Karachi")
    assert matched is True
    assert v_match["volunteer_id"] == "v1"

    # Area with no matching volunteer -> fallback to first available
    v_fallback, matched = _select_volunteer(volunteers, "Quetta City")
    assert matched is False
    assert v_fallback["volunteer_id"] == "v1"


@pytest.mark.asyncio
async def test_deduplication_returns_existing_dispatched_case(mock_db, mock_sheets):
    """Identical phone + crisis_type + description within window returns existing DISPATCHED case."""
    intake_resp = {
        "applicant_name": "Tariq",
        "phone": "+92-300-5555555",
        "location_normalized": "Rawalpindi",
        "crisis_type": "food",
        "family_size": 4,
        "income_monthly": 0,
        "has_children": True,
        "medical_emergency": False,
        "language_detected": "urdu",
        "description_en": "Food required for 4 members.",
    }

    dispatch_resp = {
        "dispatch_status": "DISPATCHED",
        "volunteer_name": "Some Vol",
        "ticket_id": "TKT-999",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 7.0, "severity_level": "HIGH", "time_sensitivity": "TODAY"}
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Distribute food."}
        if "DispatchAgent" in system_prompt:
            return dispatch_resp
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case1 = await run_pipeline(raw_input="Tariq 03005555555 Rawalpindi food")

    # Ensure case1 is DISPATCHED before second call
    assert case1.dispatch_status == DispatchStatus.DISPATCHED

    # Second submission should return the same case
    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case2 = await run_pipeline(raw_input="Tariq 03005555555 Rawalpindi food")

    assert case1.case_id == case2.case_id


@pytest.mark.asyncio
async def test_deduplication_failed_case_is_reprocessed(mock_db, mock_sheets):
    """A FAILED duplicate must be reprocessed (not returned as-is)."""
    from backend.services.pipeline import _DEDUP_CACHE, compute_dedup_hash

    # Manually inject a FAILED case into the dedup cache
    failed_case = CaseObject(
        case_id="failed-case-001",
        phone="03001111111",
        crisis_type="food",
        description_original="Need food",
        dispatch_status=DispatchStatus.FAILED,
    )
    dedup_hash = compute_dedup_hash("03001111111", "food", "Need food")
    _DEDUP_CACHE[dedup_hash] = (__import__("time").time(), failed_case)

    intake_resp = {
        "applicant_name": "New Person",
        "phone": "03001111111",
        "crisis_type": "food",
        "description_en": "Need food",
        "description_original": "Need food",
        "family_size": 1,
        "income_monthly": 0,
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 5.0, "severity_level": "MEDIUM", "time_sensitivity": "TODAY"}
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Provide food."}
        if "DispatchAgent" in system_prompt:
            return {"dispatch_status": "DISPATCHED", "volunteer_name": "Vol A"}
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case = await run_pipeline(raw_input="Need food 03001111111")

    # Must be a fresh case, NOT the failed one
    assert case.case_id != "failed-case-001"


@pytest.mark.asyncio
async def test_severity_score_clamping():
    """Severity score is safely clamped to 0.0 - 10.0."""
    from agents.severity_impact.agent import run
    case = CaseObject(
        case_id="clamp-test",
        crisis_type="food",
        validation_status=ValidationStatus.VALID,
    )

    with patch("backend.services.gemini_service.run_agent_prompt", return_value={"severity_score": 150.0}):
        result = await run(case)
        assert result.severity_score == 10.0

    with patch("backend.services.gemini_service.run_agent_prompt", return_value={"severity_score": -10.0}):
        result = await run(case)
        assert result.severity_score == 0.0

    with patch("backend.services.gemini_service.run_agent_prompt", return_value={"severity_score": "not-a-number"}):
        result = await run(case)
        assert 0.0 <= result.severity_score <= 10.0


@pytest.mark.asyncio
async def test_unknown_crisis_type_keeps_original_sets_pending_manual():
    """Unknown crisis_type is NOT defaulted to 'food'. Original is kept in crisis_type_raw; case is PENDING_MANUAL."""
    from agents.intake.agent import run
    fake_gemini_result = {
        "applicant_name": "Test",
        "phone": "+92-300-1111111",
        "location_normalized": "Karachi",
        "crisis_type": "alien_invasion_crisis",
        "family_size": 2,
        "income_monthly": 0,
        "description_en": "Unknown disaster",
    }
    with patch("backend.services.gemini_service.run_intake_agent", return_value=fake_gemini_result):
        case = await run("Help with alien invasion")
        # Must NOT be "food"
        assert case.crisis_type != "food"
        # crisis_type should be None (unrecognized)
        assert case.crisis_type is None
        # Original value preserved in trace
        assert any("alien_invasion" in t.reasoning for t in case.agent_trace)
        # Case routed for human review
        assert case.dispatch_status == DispatchStatus.PENDING_MANUAL


# ── TEST 5: Sheets and Firestore Failures ────────────────────────────

@pytest.mark.asyncio
async def test_sheets_failure_does_not_fail_case(mock_db):
    """If Google Sheets update raises an exception, the case still completes successfully in Firestore."""
    intake_resp = {
        "applicant_name": "Kareem",
        "phone": "+92-300-7777777",
        "location_normalized": "Karachi",
        "crisis_type": "food",
        "family_size": 3,
        "income_monthly": 0,
    }

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.mcp_router.mcp_router.route", side_effect=Exception("Google Sheets Quota Exceeded")):
        case = await run_pipeline(raw_input="Kareem needs food in Karachi")

    # Pipeline succeeded despite Sheets error
    assert case.case_id in mock_db["cases"]
    assert case.ticket_id is not None


@pytest.mark.asyncio
async def test_firestore_write_failure_returns_error_and_logs_payload(mock_db, mock_sheets):
    """If Firestore upsert fails, the pipeline still returns the case (not crash), and logs the full payload."""
    import logging

    intake_resp = {
        "applicant_name": "Zahra",
        "phone": "+92-300-9191919",
        "location_normalized": "Islamabad",
        "crisis_type": "medical",
        "family_size": 2,
        "income_monthly": 0,
        "description_en": "Needs medicine.",
    }

    async def fail_upsert(case_dict):
        raise RuntimeError("Firestore unavailable")

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 7.0, "severity_level": "HIGH", "time_sensitivity": "TODAY"}
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Emergency medicine."}
        if "DispatchAgent" in system_prompt:
            return {"dispatch_status": "DISPATCHED", "volunteer_name": "Vol X"}
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini), \
         patch("backend.services.firebase_service.upsert_case", side_effect=fail_upsert):
        # Pipeline must NOT raise — it handles the Firestore error gracefully
        case = await run_pipeline(raw_input="Zahra Islamabad medicine")

    # Case was returned (pipeline did not crash)
    assert case is not None
    assert case.applicant_name == "Zahra"
    # Stage errors accumulate Firestore failures
    assert len(case.stage_errors) > 0


# ── TEST 6: INVALID path reaching final stored state + correct sheet ─

@pytest.mark.asyncio
async def test_invalid_case_reaches_rejected_sheet(mock_db, mock_sheets):
    """INVALID validation_status case reaches a final stored state and is routed to 'rejected' sheet."""
    intake_resp = {
        "applicant_name": "Fake Applicant",
        "phone": "+92-300-0000000",
        "location_normalized": "Unknown",
        "crisis_type": "food",
        "family_size": 1,
        "income_monthly": 0,
        "description_en": "Spam submission.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {
                "validation_status": "INVALID",
                "validation_reasons": ["Duplicate fraud submission.", "Phone number blacklisted."],
                "fraud_signals": ["Known fraud pattern"],
            }
        # Other agents shouldn't matter much since dispatch will short-circuit
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case = await run_pipeline(raw_input="Fake food request")

    # Case must be in a final stored state
    assert case.case_id in mock_db["cases"]
    # dispatch_status must reflect failure (validation_status=INVALID -> FAILED in dispatch)
    assert case.dispatch_status == DispatchStatus.FAILED
    # Sheets must have been called with 'rejected' tab
    sheet_calls = [p["target_sheet"] for _, _, p in mock_sheets]
    assert "rejected" in sheet_calls, f"Expected 'rejected' sheet call, got: {sheet_calls}"


# ── TEST 7: Action and Dispatch Gemini failures ──────────────────────

@pytest.mark.asyncio
async def test_action_gemini_failure_uses_fallback_pipeline_continues(mock_db, mock_sheets):
    """Action agent Gemini returns None -> fallback template applied, pipeline continues to dispatch."""
    intake_resp = {
        "applicant_name": "Hassan",
        "phone": "+92-300-6666666",
        "location_normalized": "Karachi",
        "crisis_type": "food",
        "family_size": 3,
        "income_monthly": 0,
        "description_en": "Needs food urgently.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 8.0, "severity_level": "HIGH", "time_sensitivity": "TODAY"}
        if "ActionAgent" in system_prompt:
            return None  # Failure — triggers fallback
        if "DispatchAgent" in system_prompt:
            return {"dispatch_status": "DISPATCHED", "volunteer_name": "Vol Y"}
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case = await run_pipeline(raw_input="Hassan needs food")

    # Pipeline must have continued — case is in final state
    assert case.case_id in mock_db["cases"]
    assert case.ticket_id is not None
    # Action plan fallback must be set (not None)
    assert case.action_plan is not None


@pytest.mark.asyncio
async def test_dispatch_gemini_failure_uses_deterministic_fallback(mock_db, mock_sheets):
    """Dispatch agent Gemini returns None -> deterministic fallback, case dispatched or pending_manual."""
    intake_resp = {
        "applicant_name": "Nadia",
        "phone": "+92-300-8888888",
        "location_normalized": "Lahore",
        "crisis_type": "medical",
        "family_size": 2,
        "income_monthly": 0,
        "description_en": "Medical emergency.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 9.0, "severity_level": "CRITICAL", "time_sensitivity": "IMMEDIATE"}
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Emergency medical response."}
        if "DispatchAgent" in system_prompt:
            return None  # Failure — triggers deterministic fallback
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        case = await run_pipeline(raw_input="Nadia medical emergency Lahore")

    # Case stored with a valid final status
    assert case.case_id in mock_db["cases"]
    assert case.ticket_id is not None
    # Must be DISPATCHED (volunteer available) or PENDING_MANUAL (no volunteer)
    assert case.dispatch_status in (DispatchStatus.DISPATCHED, DispatchStatus.PENDING_MANUAL)


# ── TEST 8: Malformed spreadsheet row ───────────────────────────────

@pytest.mark.asyncio
async def test_malformed_spreadsheet_row_handled(mock_db, mock_sheets):
    """
    Malformed (all-empty) spreadsheet rows produce no entries
    (the route strips empty rows before pipeline). Non-empty garbage
    rows should still not crash the pipeline.
    """
    # A row with only garbage text: pipeline should not crash
    garbage_input = ";;;;;;123;;;???"

    intake_resp = {
        "applicant_name": None,
        "phone": None,
        "crisis_type": "food",
        "family_size": 1,
        "income_monthly": 0,
        "description_en": "Could not parse.",
        "location_normalized": None,
    }

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp):
        case = await run_pipeline(raw_input=garbage_input, submission_source="spreadsheet")

    # Must not crash — returns a case in some terminal state
    assert case is not None
    assert case.dispatch_status in (
        DispatchStatus.DISPATCHED,
        DispatchStatus.PENDING_MANUAL,
        DispatchStatus.FAILED,
    )


# ── TEST 9: End-to-End via FastAPI TestClient ───────────────────────

def test_api_submit_raw_oversized_input_rejected():
    """Input exceeding 10,000 characters is rejected with 400 Bad Request."""
    client = TestClient(app)
    huge_input = "a" * 10001
    res = client.post("/api/v1/submit/raw", json={"raw_input": huge_input})
    assert res.status_code == 400
    assert "exceeds maximum allowed length" in res.json()["detail"]


def test_api_submit_raw_empty_rejected():
    """Empty input is rejected with 400 Bad Request."""
    client = TestClient(app)
    res = client.post("/api/v1/submit/raw", json={"raw_input": "   "})
    assert res.status_code == 400
    assert "raw_input cannot be empty" in res.json()["detail"]


def test_api_submit_spreadsheet_oversized_rows_rejected():
    """Spreadsheet with >100 rows is rejected with 400 Bad Request."""
    client = TestClient(app)
    csv_content = "Name,Phone,Location,Crisis\n" + "\n".join([f"Person {i},03001234567,Karachi,food" for i in range(105)])
    file_bytes = csv_content.encode("utf-8")

    res = client.post(
        "/api/v1/submit/spreadsheet",
        files={"file": ("test.csv", file_bytes, "text/csv")},
    )
    assert res.status_code == 400
    assert "exceeds maximum allowed limit of 100 rows" in res.json()["detail"]


def test_api_submit_spreadsheet_csv_streaming(mock_db, mock_sheets):
    """Spreadsheet upload streams NDJSON progress per row."""
    client = TestClient(app)
    csv_content = "Name,Phone,Location,Crisis\nFatima,03001234567,Karachi,food\nAli,03211234567,Lahore,medical\n"

    intake_resp = {
        "applicant_name": "Test",
        "phone": "+92-300-1234567",
        "location_normalized": "Karachi",
        "crisis_type": "food",
        "family_size": 2,
        "income_monthly": 0,
    }

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp):
        res = client.post(
            "/api/v1/submit/spreadsheet",
            files={"file": ("test.csv", csv_content.encode("utf-8"), "text/csv")},
        )
        assert res.status_code == 200
        lines = [line for line in res.text.strip().split("\n") if line]
        assert len(lines) == 2
        data1 = json.loads(lines[0])
        assert data1["row"] == 1
        assert data1["total"] == 2
        assert data1["percentage"] == 50


def test_api_submit_raw_happy_path_via_testclient(mock_db, mock_sheets):
    """Happy path: /submit/raw returns success=True with status, ticket, and case_id."""
    client = TestClient(app)

    intake_resp = {
        "applicant_name": "Ahmad",
        "phone": "+92-300-2020202",
        "location_normalized": "Karachi",
        "crisis_type": "food",
        "family_size": 4,
        "income_monthly": 0,
        "has_children": True,
        "medical_emergency": False,
        "language_detected": "urdu",
        "description_en": "Ahmad needs food urgently.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 8.5, "severity_level": "CRITICAL", "time_sensitivity": "IMMEDIATE"}
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Distribute emergency food ration."}
        if "DispatchAgent" in system_prompt:
            return {
                "dispatch_status": "DISPATCHED",
                "volunteer_name": "Tariq Karachi",
                "volunteer_id": "vol-khi-01",
                "sms_draft": "Food on its way!",
                "volunteer_instruction": "Go to Karachi.",
                "reasoning": "Matched Karachi volunteer.",
            }
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        res = client.post("/api/v1/submit/raw?sync=true", json={
            "raw_input": "Ahmad Karachi food needed 03002020202",
            "submission_source": "flutter_app",
        })

    assert res.status_code == 200
    body = res.json()
    assert body["success"] is True
    assert body["status"] == "dispatched"
    assert body["case_id"] is not None
    assert body["ticket_id"] is not None
    assert body["dispatch_status"] == "DISPATCHED"
    assert body["message"] != ""


def test_api_submit_raw_async_and_poll_via_testclient(mock_db, mock_sheets):
    """Default async /submit/raw returns processing immediately, then /cases/{id} reflects completion."""
    client = TestClient(app)

    intake_resp = {
        "applicant_name": "Zainab",
        "phone": "+92-300-3030303",
        "location_normalized": "Lahore",
        "crisis_type": "medical",
        "family_size": 3,
        "income_monthly": 0,
        "has_children": True,
        "medical_emergency": True,
        "language_detected": "english",
        "description_en": "Zainab needs urgent medical aid.",
    }

    async def fake_gemini(system_prompt, user_message, **kwargs):
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 9.0, "severity_level": "CRITICAL", "time_sensitivity": "IMMEDIATE"}
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Dispatch medical team."}
        if "DispatchAgent" in system_prompt:
            return {
                "dispatch_status": "DISPATCHED",
                "volunteer_name": "Bilal Lahore",
                "volunteer_id": "vol-lhr-01",
                "sms_draft": "Help on the way!",
                "volunteer_instruction": "Go to Lahore.",
                "reasoning": "Matched Lahore volunteer.",
            }
        return {}

    with patch("backend.services.gemini_service.run_intake_agent", return_value=intake_resp), \
         patch("backend.services.gemini_service.run_agent_prompt", side_effect=fake_gemini):
        res = client.post("/api/v1/submit/raw", json={
            "raw_input": "Zainab Lahore medical emergency 03003030303",
            "submission_source": "flutter_app",
        })

    assert res.status_code == 200
    body = res.json()
    assert body["success"] is True
    assert body["status"] == "processing"
    assert body["dispatch_status"] == "PROCESSING"
    case_id = body["case_id"]
    assert case_id is not None

    poll_res = client.get(f"/api/v1/cases/{case_id}")
    assert poll_res.status_code == 200
    poll_body = poll_res.json()
    assert poll_body["case_id"] == case_id
    assert poll_body["dispatch_status"] in ("PROCESSING", "DISPATCHED")


def test_api_submit_raw_pending_manual_success_true(mock_db, mock_sheets):
    """PENDING_MANUAL cases return success=True with status='received_for_review'."""
    client = TestClient(app)

    # Intake throws -> emergency case -> PENDING_MANUAL
    with patch("agents.intake.agent.run", side_effect=Exception("Intake down")):
        res = client.post("/api/v1/submit/raw", json={
            "raw_input": "Help me please I need food 03001231231",
        })

    assert res.status_code == 200
    body = res.json()
    # Stored safely -> success=True
    assert body["success"] is True
    assert body["status"] == "received_for_review"
    assert body["dispatch_status"] == "PENDING_MANUAL"


# ════════════════════════════════════════════════════════════
# 9. QUOTA, MOCK MODE, GEMINI_AGENTS, AND CALL COUNTER TESTS
# ════════════════════════════════════════════════════════════

@pytest.mark.asyncio
async def test_llm_mode_mock_runs_pipeline_without_network(mock_db, mock_sheets, monkeypatch):
    """LLM_MODE=mock produces realistic DISPATCHED Roman Urdu food case with 0 Gemini calls."""
    monkeypatch.setenv("LLM_MODE", "mock")
    monkeypatch.setenv("GEMINI_AGENTS", "intake,validation,severity,action,dispatch")

    # Even if _generate_with_model would raise, mock mode must never call it
    with patch("backend.services.gemini_service._generate_with_model", side_effect=AssertionError("Network called in mock mode!")):
        case = await run_pipeline(
            raw_input="Mera naam Fatima hai. Karachi mein rehte hain. 4 bachay hain, khana nahi mila. 03001234567",
            submission_source="flutter_app",
        )

    assert case.dispatch_status == DispatchStatus.DISPATCHED
    assert case.crisis_type == "food"
    assert case.location_normalized == "Karachi"
    assert case.volunteer_assigned == "Tariq Karachi"
    assert case.ticket_id is not None
    assert any(t.agent == "Pipeline" and "gemini_calls=0" in t.output_summary for t in case.agent_trace)


@pytest.mark.asyncio
async def test_gemini_agents_subset_uses_deterministic_paths(mock_db, mock_sheets, monkeypatch):
    """GEMINI_AGENTS='intake,dispatch' uses deterministic paths for validation, severity, action."""
    monkeypatch.setenv("LLM_MODE", "live")
    monkeypatch.setenv("GEMINI_AGENTS", "intake,dispatch")

    called_prompts = []

    async def fake_generate(model_name, system_prompt, user_message, temperature, timeout_sec=10.0):
        called_prompts.append(system_prompt)
        if "IntakeAgent" in system_prompt or "intake" in system_prompt.lower():
            return {
                "applicant_name": "Bilal",
                "phone": "03211234567",
                "location_normalized": "Lahore",
                "crisis_type": "medical",
                "family_size": 5,
                "income_monthly": 0,
                "has_children": True,
                "medical_emergency": True,
                "language_detected": "english",
                "description_en": "Urgent dialysis needed.",
            }
        return {
            "dispatch_status": "DISPATCHED",
            "volunteer_name": "Bilal Lahore",
            "ticket_id": "TKT-MOCK-1",
            "sms_draft": "Help on the way",
            "reasoning": "Matched Lahore",
        }

    with patch("backend.services.gemini_service._generate_with_model", side_effect=fake_generate):
        case = await run_pipeline("Bilal Lahore medical dialysis 03211234567", "web_form")

    assert case.dispatch_status == DispatchStatus.DISPATCHED
    assert len(called_prompts) == 2
    assert any("deterministic_validator" in t.tool_calls for t in case.agent_trace)
    assert any("deterministic_scorer" in t.tool_calls for t in case.agent_trace)
    assert any("deterministic_planner" in t.tool_calls for t in case.agent_trace)


@pytest.mark.asyncio
async def test_daily_quota_429_no_sleep_marks_model_dead_and_fails_over(monkeypatch):
    """On 429 PerDay: do NOT sleep, mark model dead, fail over once, then return None."""
    monkeypatch.setenv("LLM_MODE", "live")
    gemini_service._dead_models.clear()
    gemini_service._initialized = True

    sleep_calls = []

    async def track_sleep(sec):
        sleep_calls.append(sec)

    attempts = []

    async def quota_fail(model_name, system_prompt, user_message, temperature, timeout_sec=10.0):
        attempts.append(model_name)
        raise RuntimeError("429 RESOURCE_EXHAUSTED quotaId: GenerateRequestsPerDayPerProjectPerModel-FreeTier")

    with patch("backend.services.gemini_service.asyncio.sleep", side_effect=track_sleep), \
         patch("backend.services.gemini_service._generate_with_model", side_effect=quota_fail):
        res = await gemini_service.run_agent_prompt(
            system_prompt="Test",
            user_message="Hello",
            model_name="gemini-3.8-flash",
        )

    assert res is None
    assert sleep_calls == []
    assert "gemini-3.8-flash" in gemini_service._dead_models
    # Primary tried once, failed over once to first fallback candidate, then stopped
    assert len(attempts) == 2
    gemini_service._dead_models.clear()


@pytest.mark.asyncio
async def test_gemini_calls_counter_tracks_per_case(mock_db, mock_sheets, monkeypatch):
    """gemini_calls counter resets per case and records total live Gemini calls in Pipeline trace."""
    monkeypatch.setenv("LLM_MODE", "live")
    monkeypatch.setenv("GEMINI_AGENTS", "intake,validation,severity,action,dispatch")
    gemini_service._initialized = True

    async def counting_generate(model_name, system_prompt, user_message, temperature, timeout_sec=10.0):
        gemini_service.increment_case_gemini_calls()
        if "IntakeAgent" in system_prompt:
            return {
                "applicant_name": "Ali",
                "phone": "03005556667",
                "location_normalized": "Karachi",
                "crisis_type": "food",
                "family_size": 3,
                "income_monthly": 0,
                "description_en": "Needs food",
            }
        if "ValidationAgent" in system_prompt:
            return {"validation_status": "VALID", "validation_reasons": []}
        if "SeverityImpactAgent" in system_prompt:
            return {"severity_score": 8.0, "severity_level": "CRITICAL", "time_sensitivity": "IMMEDIATE"}
        if "ActionAgent" in system_prompt:
            return {"action_plan": "Send aid"}
        if "DispatchAgent" in system_prompt:
            return {"dispatch_status": "DISPATCHED", "volunteer_name": "Tariq Karachi"}
        return {}

    with patch("backend.services.gemini_service._generate_with_model", side_effect=counting_generate):
        case = await run_pipeline("Ali Karachi food 03005556667", "web_form")

    assert gemini_service.get_case_gemini_calls() == 5
    assert any(t.agent == "Pipeline" and "gemini_calls=5" in t.output_summary for t in case.agent_trace)
