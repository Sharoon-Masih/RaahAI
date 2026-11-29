#!/usr/bin/env python3
# scripts/smoke_live.py
# ============================================================
# Evidence-grade smoke test for the RaahAI pipeline.
# Submits 5 cases to the stack, verifies Firestore & Google Sheets
# readback, prints per-agent blocks + PASS/FAIL table, and writes
# HTML + JSON reports under reports/.
#
# USAGE:
#   python scripts/smoke_live.py --llm-mode mock
#   python scripts/smoke_live.py --llm-mode live
#   python scripts/smoke_live.py --cleanup <run_id>
# ============================================================

from __future__ import annotations

import argparse
import asyncio
from datetime import datetime, timezone
import hashlib
import html
import json
import os
from pathlib import Path
import sys
import time
import uuid

# ── Parse CLI flags early (before importing app services) ────
_parser = argparse.ArgumentParser(description="RaahAI Evidence Smoke Test")
_parser.add_argument(
    "--llm-mode",
    choices=["live", "mock"],
    default=None,
    help="Override LLM_MODE env var ('live' or 'mock').",
)
_parser.add_argument(
    "--report",
    action=argparse.BooleanOptionalAction,
    default=True,
    help="Write HTML and JSON evidence reports to reports/ (default: on).",
)
_parser.add_argument(
    "--cleanup",
    metavar="RUN_ID",
    default=None,
    help="Delete ONLY Firestore cases with is_smoke_test=true and smoke_run_id=RUN_ID.",
)
_args = _parser.parse_args()
if _args.llm_mode:
    os.environ["LLM_MODE"] = _args.llm_mode

# ── Load .env if present (never prints key values) ──────────
try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:
    pass

_LLM_MODE = os.getenv("LLM_MODE", "live").strip().lower()

# ── Validate required env vars exist (do NOT print values) ───
_REQUIRED_ENV = ["FIREBASE_PROJECT_ID"] if (_LLM_MODE == "mock" or _args.cleanup) else ["GEMINI_API_KEY", "FIREBASE_PROJECT_ID"]
_missing = [k for k in _REQUIRED_ENV if not os.getenv(k)]
if _missing:
    print(f"[smoke] ERROR: Missing required env vars: {', '.join(_missing)}")
    sys.exit(1)

# Add project root to path
PROJECT_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PROJECT_ROOT))

from backend.services import firebase_service, gemini_service, sheets_service
from backend.services.mcp_router import mcp_router
from backend.services.pipeline import run_pipeline
from shared.schemas import DispatchStatus


_AGENT_MODELS = {
    "IntakeAgent": "gemini-3.1-flash-lite",
    "ValidationAgent": "gemini-3.1-flash-lite",
    "SeverityImpactAgent": "gemini-3.1-flash-lite",
    "ActionAgent": "gemini-3.1-flash-lite",
    "DispatchAgent": "gemini-3.1-flash-lite",
}

_AGENT_KEYS = {
    "IntakeAgent": "intake",
    "ValidationAgent": "validation",
    "SeverityImpactAgent": "severity",
    "ActionAgent": "action",
    "DispatchAgent": "dispatch",
}


def _model_label_for_agent(agent_name: str, tool_calls: list[str] | None = None) -> str:
    mode = gemini_service.get_llm_mode()
    key = _AGENT_KEYS.get(agent_name, "")
    if tool_calls and any(t.startswith("deterministic_") for t in tool_calls):
        return "deterministic"
    if not gemini_service.is_gemini_enabled_for(key):
        return "deterministic"
    if mode == "mock":
        return "mock"
    return _AGENT_MODELS.get(agent_name, os.getenv("GEMINI_MODEL", "gemini-3.1-flash-lite"))


def _build_smoke_cases(run_id: str) -> list[tuple[str, str, str]]:
    run_digits = f"{int(hashlib.sha256(run_id.encode()).hexdigest()[:4], 16) % 9000 + 1000}"
    food_phone = f"0300123{run_digits}"
    med_phone = f"0321123{run_digits}"
    min_phone = f"0300999{run_digits}"

    food_text = (
        f"Mera naam sheh hai. Hum Karachi mein rehte hain. 6 bachay hain, "
        f"5 din se khana nahi mila. Phone: {food_phone}. Gulshan e Memar area."
    )
    return [
        ("1_roman_urdu_food", food_text, "flutter_app"),
        (
            "2_medical_emergency",
            (
                f"Name: Mohammad maah. Location: Lahore, banori Town. Phone: {med_phone}. "
                f"Crisis: Medical emergency. My father needs dialysis twice a week but we "
                f"cannot afford it. Income: Rs 0. Family size:  including 2 children."
            ),
            "web_form",
        ),
        ("3_gibberish", "asdfasdf 123 ??? ;;; zxcvzxcv", "web_form"),
        ("4_duplicate_food", food_text, "flutter_app"),
        ("5_minimal_input", f"Need help. {min_phone}.", "staff_entry"),
    ]


def _compute_sheet_tab(case) -> str:
    if case.dispatch_status == DispatchStatus.FAILED:
        return "rejected"
    if case.dispatch_status == DispatchStatus.PENDING_MANUAL:
        return "needs_review"
    if case.severity_level and case.severity_level.value in ("HIGH", "CRITICAL"):
        return "high_priority"
    return "low_priority"


def _extract_agent_blocks(case, t0: float, sheet_tab: str) -> list[dict]:
    """Build per-agent structured evidence blocks from CaseObject + trace."""
    trace_map: dict[str, dict] = {}
    prev_ts = datetime.fromtimestamp(t0, tz=timezone.utc)
    for tr in case.agent_trace:
        try:
            cur_ts = datetime.fromisoformat(tr.timestamp.replace("Z", "+00:00"))
            delta = max(0.0, round((cur_ts - prev_ts).total_seconds(), 2))
            prev_ts = cur_ts
        except Exception:
            delta = 0.0
        trace_map[tr.agent] = {
            "time_s": delta,
            "tool_calls": tr.tool_calls or [],
            "action": tr.action,
        }

    def _entry(name: str, fields: dict) -> dict:
        info = trace_map.get(name, {})
        tcalls = info.get("tool_calls", [])
        return {
            "agent": name,
            "model": _model_label_for_agent(name, tcalls),
            "time_s": info.get("time_s", 0.0),
            "fields": fields,
        }

    return [
        _entry("IntakeAgent", {
            "name": case.applicant_name,
            "phone": case.phone,
            "location": case.location_normalized,
            "crisis_type": case.crisis_type,
            "language": case.language_detected.value if case.language_detected else None,
            "flags": {"has_children": case.has_children, "medical_emergency": case.medical_emergency},
        }),
        _entry("ValidationAgent", {
            "status": case.validation_status.value if case.validation_status else None,
            "reasons": case.validation_reasons,
            "fraud_signals": case.fraud_signals,
        }),
        _entry("SeverityImpactAgent", {
            "score": case.severity_score,
            "level": case.severity_level.value if case.severity_level else None,
            "time_sensitivity": case.time_sensitivity.value if case.time_sensitivity else None,
            "scoring_breakdown": case.scoring_breakdown,
        }),
        _entry("ActionAgent", {
            "action_plan": case.action_plan,
            "resources": case.resource_request,
            "volunteer_profile": case.volunteer_profile_request,
        }),
        _entry("DispatchAgent", {
            "volunteer": case.volunteer_assigned,
            "ticket": case.ticket_id,
            "sheet_tab": sheet_tab,
            "sms_draft": case.sms_draft,
        }),
    ]


def _evaluate_case(case_name: str, case, sheet_tab: str, fs_found: bool, sheets_found: bool, first_food_case_id: str | None) -> tuple[bool, str]:
    if not fs_found:
        return False, "Firestore readback NOT FOUND"
    if case_name == "1_roman_urdu_food":
        ok = (
            case.dispatch_status == DispatchStatus.DISPATCHED
            and sheet_tab == "high_priority"
            and bool(case.volunteer_assigned)
            and "karachi" in (case.volunteer_assigned or "").lower()
            and sheets_found
        )
        return ok, "OK" if ok else f"status={case.dispatch_status.value}, vol={case.volunteer_assigned}, sheet={sheet_tab}, sheets_found={sheets_found}"
    if case_name == "2_medical_emergency":
        ok = (
            case.dispatch_status == DispatchStatus.DISPATCHED
            and sheet_tab == "high_priority"
            and bool(case.volunteer_assigned)
            and "lahore" in (case.volunteer_assigned or "").lower()
            and sheets_found
        )
        return ok, "OK" if ok else f"status={case.dispatch_status.value}, vol={case.volunteer_assigned}, sheet={sheet_tab}, sheets_found={sheets_found}"
    if case_name in ("3_gibberish", "5_minimal_input"):
        ok = case.dispatch_status == DispatchStatus.PENDING_MANUAL and sheet_tab == "needs_review" and sheets_found
        return ok, "OK" if ok else f"status={case.dispatch_status.value}, sheet={sheet_tab}, sheets_found={sheets_found}"
    if case_name == "4_duplicate_food":
        ok = first_food_case_id is not None and case.case_id == first_food_case_id
        return ok, "Cache/dedup hit" if ok else f"Expected {first_food_case_id}, got {case.case_id}"
    return True, "OK"


def _write_reports(report_data: dict, utc_stamp: str, mode: str) -> tuple[Path, Path]:
    reports_dir = PROJECT_ROOT / "reports"
    reports_dir.mkdir(parents=True, exist_ok=True)
    stem = f"smoke_{utc_stamp}_{mode}"
    json_path = reports_dir / f"{stem}.json"
    html_path = reports_dir / f"{stem}.html"

    json_path.write_text(json.dumps(report_data, indent=2, default=str), encoding="utf-8")

    mode_upper = mode.upper()
    warn_html = (
        '<div style="background:#fff3cd;border:2px solid #ffc107;padding:12px;font-weight:bold;margin:12px 0;">'
        'MOCK = fake AI answers, not evidence of AI quality</div>'
        if mode == "mock"
        else ""
    )
    model_rows = "".join(
        f"<tr><td>{html.escape(k)}</td><td><code>{html.escape(v)}</code></td></tr>"
        for k, v in report_data["models_per_agent"].items()
    )
    case_sections = []
    for c in report_data["cases"]:
        badge = "PASS" if c["passed"] else "FAIL"
        badge_color = "#198754" if c["passed"] else "#dc3545"
        agent_rows = "".join(
            f"<tr><td><b>{html.escape(a['agent'])}</b></td>"
            f"<td><code>{html.escape(a['model'])}</code></td>"
            f"<td>{a['time_s']}s</td>"
            f"<td><pre style='margin:0;white-space:pre-wrap'>{html.escape(json.dumps(a['fields'], indent=2, default=str))}</pre></td></tr>"
            for a in c["agents"]
        )
        case_sections.append(
            f"<h3>{html.escape(c['case_name'])} "
            f"<span style='background:{badge_color};color:#fff;padding:2px 8px;border-radius:4px'>{badge}</span></h3>"
            f"<p>case_id=<code>{html.escape(c['case_id'])}</code> | status=<b>{html.escape(c['status'])}</b> | "
            f"sheet=<code>{html.escape(c['sheet_tab'])}</code> | gemini_calls={c['gemini_calls']} | "
            f"elapsed={c['elapsed_s']}s | Firestore=<b>{c['firestore_readback']}</b> | Sheets=<b>{c['sheets_readback']}</b> | "
            f"note={html.escape(c['note'])}</p>"
            f"<table border='1' cellspacing='0' cellpadding='6' style='border-collapse:collapse;width:100%'>"
            f"<tr><th>Agent</th><th>Model</th><th>Time</th><th>Fields</th></tr>{agent_rows}</table>"
        )

    html_content = f"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>RaahAI Smoke Report ({mode_upper})</title></head>
<body style="font-family:system-ui,sans-serif;max-width:1100px;margin:24px auto;padding:0 16px;">
  <h1 style="font-size:32px;margin-bottom:4px;">RaahAI Smoke Report — <span style="color:{'#d97706' if mode=='mock' else '#198754'}">{mode_upper}</span></h1>
  <p><b>UTC Time:</b> {html.escape(report_data['utc_time'])} | <b>Run ID:</b> <code>{html.escape(report_data['run_id'])}</code> | <b>Total Gemini Calls:</b> {report_data['total_gemini_calls']}</p>
  {warn_html}
  <h2>Model Configuration per Agent</h2>
  <table border="1" cellspacing="0" cellpadding="6" style="border-collapse:collapse;"><tr><th>Agent</th><th>Model / Mode</th></tr>{model_rows}</table>
  <h2>Case Results</h2>
  {"".join(case_sections)}
</body></html>"""
    html_path.write_text(html_content, encoding="utf-8")
    return html_path, json_path


def run_cleanup(run_id: str) -> None:
    firebase_service.initialize_firebase()
    db = firebase_service.get_db()
    docs = [
        d for d in db.collection("cases").where("is_smoke_test", "==", True).where("smoke_run_id", "==", run_id).stream()
    ]
    if not docs:
        print(f"[cleanup] No smoke test cases found for run_id={run_id}.")
        return
    print(f"[cleanup] Found {len(docs)} smoke test case(s) for run_id={run_id}:")
    for d in docs:
        data = d.to_dict()
        print(f"  - {d.id} ({data.get('applicant_name')}, {data.get('dispatch_status')})")
    confirm = input(f"Delete these {len(docs)} Firestore document(s)? Type 'yes' to confirm: ").strip().lower()
    if confirm != "yes":
        print("[cleanup] Aborted.")
        return
    for d in docs:
        d.reference.delete()
    print(f"[cleanup] Deleted {len(docs)} document(s).")


async def run_smoke_tests() -> None:
    mode = gemini_service.get_llm_mode()
    utc_now = datetime.now(timezone.utc)
    utc_stamp = utc_now.strftime("%Y%m%d_%H%M%S")
    run_id = f"{utc_stamp}-{uuid.uuid4().hex[:4]}"

    print("\n" + "=" * 74)
    print(f"  RaahAI Smoke Test | MODE: {mode.upper()} | RUN_ID: {run_id}")
    if mode == "mock":
        print("  WARNING: MOCK = fake AI answers, not evidence of AI quality")
    print("=" * 74)

    firebase_service.initialize_firebase()
    if mode != "mock":
        gemini_service.initialize_gemini()
    mcp_router.register("firebase", firebase_service)
    mcp_router.register("sheets", sheets_service)
    print(f"[smoke] MCP tools registered: {mcp_router.available_tools()}")

    smoke_cases = _build_smoke_cases(run_id)
    results = []
    total_gemini_calls = 0
    first_food_case_id: str | None = None

    for case_name, raw_input, source in smoke_cases:
        print(f"\n{'─' * 74}")
        print(f"[{case_name}] Submitting ({len(raw_input)} chars, source={source})")
        t0 = time.time()
        case = await run_pipeline(raw_input=raw_input, submission_source=source)
        elapsed = round(time.time() - t0, 2)
        calls = gemini_service.get_case_gemini_calls()

        # Tag smoke case in Firestore
        try:
            await firebase_service.update_case_fields(
                case.case_id,
                {"is_smoke_test": True, "smoke_run_id": run_id},
            )
        except Exception as exc:
            print(f"  [warn] Failed to tag smoke metadata in Firestore: {exc}")

        if case_name == "1_roman_urdu_food":
            first_food_case_id = case.case_id

        sheet_tab = _compute_sheet_tab(case)
        is_dedup_hit = (case_name == "4_duplicate_food" and case.case_id == first_food_case_id)
        if not is_dedup_hit:
            total_gemini_calls += calls

        # Read back from Firestore & Sheets (verify, don't assume)
        fs_doc = await firebase_service.get_case(case.case_id)
        fs_found = fs_doc is not None
        sheets_found = await sheets_service.find_case_in_sheet(case.case_id, sheet_tab)

        agent_blocks = _extract_agent_blocks(case, t0, sheet_tab)
        passed, note = _evaluate_case(case_name, case, sheet_tab, fs_found, sheets_found, first_food_case_id)

        print(f"  case_id={case.case_id} | status={case.dispatch_status.value} | gemini_calls={calls} | elapsed={elapsed}s")
        print(f"  Readback: Firestore={'FOUND' if fs_found else 'NOT FOUND'} | Sheets[{sheet_tab}]={'FOUND' if sheets_found else 'NOT FOUND'}")
        for blk in agent_blocks:
            print(f"    ┌─ {blk['agent']} (model={blk['model']}, time={blk['time_s']}s)")
            for fk, fv in blk["fields"].items():
                print(f"    │   {fk}: {fv}")

        results.append({
            "case_name": case_name,
            "case_id": case.case_id,
            "status": case.dispatch_status.value,
            "sheet_tab": sheet_tab,
            "gemini_calls": calls,
            "elapsed_s": elapsed,
            "firestore_readback": "FOUND" if fs_found else "NOT FOUND",
            "sheets_readback": "FOUND" if sheets_found else "NOT FOUND",
            "passed": passed,
            "note": note,
            "agents": agent_blocks,
        })

    print("\n" + "=" * 74)
    print(f"  FINAL PASS/FAIL SUMMARY (MODE={mode.upper()}, TOTAL GEMINI CALLS={total_gemini_calls})")
    print("=" * 74)
    print(f"  {'Case':<22} {'Result':<7} {'Status':<15} {'Sheet':<14} {'FS':<6} {'Sheets':<9} {'Time'}")
    print("  " + "-" * 70)
    for r in results:
        res_lbl = "PASS" if r["passed"] else "FAIL"
        print(
            f"  {r['case_name']:<22} {res_lbl:<7} {r['status']:<15} {r['sheet_tab']:<14} "
            f"{r['firestore_readback']:<6} {r['sheets_readback']:<9} {r['elapsed_s']}s"
        )
    print("=" * 74)

    if _args.report:
        models_per_agent = {name: _model_label_for_agent(name) for name in _AGENT_MODELS}
        report_data = {
            "mode": mode,
            "utc_time": utc_now.isoformat(),
            "run_id": run_id,
            "models_per_agent": models_per_agent,
            "total_gemini_calls": total_gemini_calls,
            "cases": results,
        }
        html_path, json_path = _write_reports(report_data, utc_stamp, mode)
        print(f"\n[smoke] HTML report: {html_path}")
        print(f"[smoke] JSON report: {json_path}")


if __name__ == "__main__":
    if _args.cleanup:
        run_cleanup(_args.cleanup)
    else:
        asyncio.run(run_smoke_tests())
