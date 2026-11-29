#!/usr/bin/env python3
# scripts/one_case_report.py
# ============================================================
# Sends case(s) through the real 5-agent pipeline (LLM_MODE=live)
# and prints a console report: per agent -> which model was really
# called, did Gemini answer or did the fallback take over, how long,
# and the exact error.
#
# It changes NO project file. It only watches calls from outside.
#
# RUN (project root):
#     python scripts/one_case_report.py
#
# OPTIONS (environment variables, PowerShell syntax):
#     $env:RUNS="3"                  # send 3 cases one after another
#     $env:GEMINI_TRANSPORT="rest"   # test REST instead of grpc (default grpc)
# Remove them afterwards:  Remove-Item Env:RUNS ; Remove-Item Env:GEMINI_TRANSPORT
# ============================================================

from __future__ import annotations

import asyncio
import logging
import os
import random
import sys
import time
from pathlib import Path

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
load_dotenv(ROOT / ".env")
os.environ["LLM_MODE"] = "live"          # force live, never mock

try:                                      # Windows consoles: avoid unicode crashes
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

logging.basicConfig(level=logging.WARNING, format="    [log] %(levelname)s %(name)s: %(message)s")
logging.getLogger("backend.services.gemini_service").setLevel(logging.INFO)
logging.getLogger("backend.services.pipeline").setLevel(logging.INFO)

from backend.config import settings                                   # noqa: E402
from backend.services import firebase_service, gemini_service, sheets_service  # noqa: E402
from backend.services.mcp_router import mcp_router                    # noqa: E402
from backend.services.pipeline import run_pipeline                    # noqa: E402

AGENTS = ["IntakeAgent", "ValidationAgent", "SeverityImpactAgent", "ActionAgent", "DispatchAgent"]
AGENT_KEYS = ["intake", "validation", "severity", "action", "dispatch"]
TRANSPORT = os.getenv("GEMINI_TRANSPORT", "grpc").strip().lower()
RUNS = max(1, int(os.getenv("RUNS", "1")))

# ── Tracker: records every REAL Gemini attempt ───────────────
CALLS: list[dict] = []
_orig_generate = gemini_service._generate_with_model


async def _tracked_generate(model_name, system_prompt, user_message, temperature, timeout_sec=10.0):
    agent = next((a for a in AGENTS if f"Your name is {a}" in system_prompt), "UnknownAgent")
    rec = {"agent": agent, "model": str(model_name), "result": "?", "secs": 0.0}
    t0 = time.perf_counter()
    try:
        out = await _orig_generate(
            model_name=model_name,
            system_prompt=system_prompt,
            user_message=user_message,
            temperature=temperature,
            timeout_sec=timeout_sec,
        )
        rec["result"] = "OK" if isinstance(out, dict) else "BAD_JSON (not a JSON object)"
        return out
    except BaseException as exc:          # record, then re-raise unchanged
        rec["result"] = f"{type(exc).__name__}: {str(exc)[:200]}".replace("\n", " ")
        raise
    finally:
        rec["secs"] = round(time.perf_counter() - t0, 2)
        CALLS.append(rec)


gemini_service._generate_with_model = _tracked_generate


# ── Helpers ──────────────────────────────────────────────────
def line(title: str = "") -> None:
    print("\n" + "=" * 78)
    if title:
        print(f"  {title}")
        print("=" * 78)


def val(x):
    return getattr(x, "value", x)


def source_of(agent: str, calls: list[dict]) -> tuple[str, str]:
    mine = [c for c in calls if c["agent"] == agent]
    ok = [c for c in mine if c["result"] == "OK"]
    if ok:
        return "GEMINI OK", ok[-1]["model"]
    if mine:
        return "FALLBACK (Gemini failed)", mine[-1]["model"]
    return "NO GEMINI CALL", "-"


def preflight() -> None:
    line("1) PRE-FLIGHT (settings and models)")
    enabled = [k for k in AGENT_KEYS if gemini_service.is_gemini_enabled_for(k)]
    print(f"  GEMINI_API_KEY set   : {bool(os.getenv('GEMINI_API_KEY'))}")
    print(f"  LLM_MODE             : {gemini_service.get_llm_mode()}")
    print(f"  Gemini enabled for   : {enabled}")
    print(f"  GEMINI_MODEL (.env)  : {settings.GEMINI_MODEL}")
    print(f"  transport            : {TRANSPORT}   | runs: {RUNS}")
    print(
        f"  timeouts             : per call {gemini_service.get_call_timeout_sec()}s | "
        f"total budget {gemini_service.get_total_budget_sec()}s | "
        f"stage {os.getenv('PIPELINE_STAGE_TIMEOUT_SEC', '30.0')}s"
    )
    wanted = set(gemini_service._MODEL_CANDIDATES) | {"gemini-3.1-flash-lite", settings.GEMINI_MODEL}
    try:
        import google.generativeai as genai

        available = {
            m.name.replace("models/", "")
            for m in genai.list_models()
            if "generateContent" in m.supported_generation_methods
        }
        for name in sorted(n for n in wanted if n):
            print(f"  model {name:<26}: {'listed' if name in available else 'NOT LISTED for this key'}")
    except Exception as exc:
        print(f"  list_models FAILED   : {type(exc).__name__}: {str(exc)[:200]}")


def report(case, total_secs: float, calls: list[dict], verbose: bool) -> dict:
    trace_by_agent = {t.agent: t for t in case.agent_trace}
    warnings = []

    if verbose:
        line("3) PER-AGENT REPORT (what really happened)")
        print(f"  {'Agent':<21}{'Verdict':<27}{'Model':<24}{'Calls':<6}{'Secs':<7}")
        print("  " + "-" * 82)
    for a in AGENTS:
        verdict, model = source_of(a, calls)
        mine = [c for c in calls if c["agent"] == a]
        secs = round(sum(c["secs"] for c in mine), 2)
        if verbose:
            print(f"  {a:<21}{verdict:<27}{model:<24}{len(mine):<6}{secs:<7}")
        tr = trace_by_agent.get(a)
        if tr is not None and verdict != "GEMINI OK" and "gemini_api" in str(tr.tool_calls):
            warnings.append(f"{a}: trace claims 'gemini_api' but Gemini did NOT answer (trace is misleading).")

    line("4) EVERY GEMINI ATTEMPT (in order)")
    if not calls:
        print("  No Gemini call was made at all.")
    for i, c in enumerate(calls, 1):
        print(f"  #{i} {c['agent']:<21}{c['model']:<24}{c['secs']:>6}s   {c['result']}")

    if verbose:
        line("5) CASE RESULT")
        print(f"  case_id           : {case.case_id}")
        print(f"  dispatch_status   : {val(case.dispatch_status)}")
        print(f"  intake            : name={case.applicant_name} | phone={case.phone} | city={case.location_normalized}")
        print(f"                      crisis={val(case.crisis_type)} | family={case.family_size} | income={case.income_monthly} | lang={val(case.language_detected)}")
        print(f"  validation        : {val(case.validation_status)}")
        print(f"  severity          : {case.severity_score} | {val(case.severity_level)} | {val(case.time_sensitivity)}")
        print(f"  key_insight       : {case.key_insight}")
        plan = (case.action_plan or "").replace("\n", " ")
        print(f"  action_plan       : {plan[:160]}")
        print(f"  volunteer         : {case.volunteer_assigned}")
        print(f"  ticket_id         : {case.ticket_id}")
        print(f"  sms_draft         : {getattr(case, 'sms_draft', None)}")
        print(f"  stage_errors      : {case.stage_errors}")

    bad = [a for a in AGENTS if source_of(a, calls)[0] != "GEMINI OK"]
    line("6) VERDICT")
    if not bad and not case.stage_errors:
        print("  [PASS] All 5 agents were answered by real Gemini.")
    else:
        print(f"  [FAIL] Not answered by Gemini: {bad}")
        print("         (Agents show NO CALL if the case was INVALID/FAILED and skipped.)")
        if verbose:
            blob = " ".join(c["result"] for c in calls).upper()
            hints = []
            if "UNEXPECTED MODEL NAME" in blob:
                hints.append("A call was sent with model name None/empty -> put an explicit model string in that agent.")
            if "404" in blob or "NOT_FOUND" in blob:
                hints.append("Model name is wrong or not available for this key.")
            if "429" in blob or "RESOURCE_EXHAUSTED" in blob or "QUOTA" in blob:
                hints.append("Quota / rate limit hit -> wait, or use another key.")
            if "TIMEOUTERROR" in blob:
                hints.append("Call hung/slow past the timeout (normal answers take 1-3s).")
            if any(k in blob for k in ("API_KEY", "401", "403", "PERMISSION", "UNAUTHENTICATED")):
                hints.append("API key problem -> check GEMINI_API_KEY in .env.")
            if "BAD_JSON" in blob:
                hints.append("Gemini answered but not a JSON object -> prompt/JSON problem.")
            for h in hints:
                print(f"  HINT: {h}")
    for w in warnings:
        print(f"  WARNING: {w}")
    timeouts = sum(1 for c in calls if c["result"].startswith("TimeoutError"))
    print(f"\n  Total time: {round(total_secs, 2)}s | Gemini attempts: {len(calls)} | timeouts: {timeouts}")
    print("=" * 78)
    return {
        "verdicts": {a: source_of(a, calls)[0] for a in AGENTS},
        "timeouts": timeouts,
        "attempts": len(calls),
        "secs": round(total_secs, 1),
        "status": str(val(case.dispatch_status)),
    }


def short(v: str) -> str:
    if v == "GEMINI OK":
        return "OK"
    if v.startswith("FALLBACK"):
        return "FALLBACK"
    return "-"


async def main() -> None:
    gemini_service.initialize_gemini()
    if TRANSPORT == "rest":
        import google.generativeai as genai

        genai.configure(api_key=os.getenv("GEMINI_API_KEY"), transport="rest")
    try:
        firebase_service.initialize_firebase()
    except Exception as exc:
        print(f"[warn] Firebase init failed: {type(exc).__name__}: {str(exc)[:160]}")
    mcp_router.register("firebase", firebase_service)
    mcp_router.register("sheets", sheets_service)

    preflight()

    summaries = []
    for n in range(1, RUNS + 1):
        phone = f"03{random.choice(['00', '21', '33'])}{random.randint(1000000, 9999999)}"
        text = (
            f"Mera naam Bareera hai. Hum Karachi mein rehte hain. 6 bachay hain, "
            f"5 din se khana nahi mila. Phone: {phone}. Gulshan e Iqbal area."
        )
        line(f"2) SENDING CASE {n} of {RUNS}")
        print(f"  {text}")
        start = len(CALLS)
        t0 = time.perf_counter()
        case = await run_pipeline(raw_input=text, submission_source="web_form")
        summaries.append(report(case, time.perf_counter() - t0, CALLS[start:], verbose=(RUNS == 1)))
        if n < RUNS:
            await asyncio.sleep(3)

    if RUNS > 1:
        line(f"SUMMARY OF {RUNS} RUNS (transport={TRANSPORT})")
        print(f"  {'Run':<5}{'Intake':<9}{'Valid.':<9}{'Severity':<10}{'Action':<9}{'Dispatch':<10}{'Timeouts':<10}{'Secs':<7}")
        print("  " + "-" * 68)
        for i, s in enumerate(summaries, 1):
            v = s["verdicts"]
            print(
                f"  {i:<5}{short(v['IntakeAgent']):<9}{short(v['ValidationAgent']):<9}"
                f"{short(v['SeverityImpactAgent']):<10}{short(v['ActionAgent']):<9}{short(v['DispatchAgent']):<10}"
                f"{s['timeouts']:<10}{s['secs']:<7}"
            )
        total_to = sum(s["timeouts"] for s in summaries)
        total_att = sum(s["attempts"] for s in summaries)
        print(f"\n  Timeouts: {total_to} out of {total_att} Gemini attempts | transport={TRANSPORT}")
        print("=" * 78)


if __name__ == "__main__":
    asyncio.run(main())