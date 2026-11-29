#!/usr/bin/env python3
# scripts/gemini_speed_test.py
# ============================================================
# check_models.py showed: a TINY prompt is fast (0.6s).
# But in the pipeline, the same model timed out at 10s.
# This script finds out WHY, by testing your REAL Intake prompt in
# 3 ways:
#   grpc         = plain call (what check_models did)
#   grpc+thread  = same way the pipeline calls it (asyncio.to_thread)
#   rest         = alternative transport
#
# RUN (project root):   python scripts/gemini_speed_test.py
# Takes 1-3 minutes. If you see 429, wait 1 minute and rerun.
# ============================================================

from __future__ import annotations

import asyncio
import os
import sys
import time
from pathlib import Path

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
load_dotenv(ROOT / ".env")

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

import google.generativeai as genai  # noqa: E402

KEY = os.getenv("GEMINI_API_KEY")
TIMEOUT = float(os.getenv("SPEED_TEST_TIMEOUT", "40"))
MODELS = ["gemini-3.1-flash-lite", "gemini-3.5-flash-lite"]
MODES = ["grpc", "grpc+thread", "rest"]
INTAKE_TEXT = (
    "Mera naam Bareera hai. Hum Karachi mein rehte hain. 6 bachay hain, "
    "5 din se khana nahi mila. Phone: 03001234567. Gulshan e Iqbal area."
)

try:
    from agents.intake.prompt import INTAKE_AGENT_SYSTEM_PROMPT
except Exception as exc:
    print(f"Could not import agents.intake.prompt ({type(exc).__name__}: {exc}). Run from project root.")
    sys.exit(1)


def call(model: str, system: str, user: str, mode: str):
    genai.configure(api_key=KEY, transport="rest" if mode == "rest" else "grpc")
    m = genai.GenerativeModel(
        model_name=model,
        system_instruction=system,
        generation_config=genai.GenerationConfig(temperature=0.1, response_mime_type="application/json"),
    )

    def _do():
        return m.generate_content(user, request_options={"timeout": TIMEOUT + 5})

    t0 = time.perf_counter()
    try:
        if mode == "grpc+thread":
            r = asyncio.run(asyncio.wait_for(asyncio.to_thread(_do), timeout=TIMEOUT))
        else:
            r = _do()
        secs = time.perf_counter() - t0
        try:
            _ = r.text
            result = "OK"
        except ValueError:
            result = "EMPTY/BLOCKED"
        um = getattr(r, "usage_metadata", None)
        tokens = (
            f"in={getattr(um, 'prompt_token_count', '?')} "
            f"out={getattr(um, 'candidates_token_count', '?')}"
        )
        return secs, result, tokens
    except BaseException as exc:
        secs = time.perf_counter() - t0
        return secs, f"{type(exc).__name__}: {str(exc)[:55]}", "-"


def main() -> None:
    if not KEY:
        print("GEMINI_API_KEY missing in .env")
        return
    print(f"google-generativeai {getattr(genai, '__version__', '?')} | timeout per call: {TIMEOUT}s\n")
    print(f"{'Model':<24}{'Prompt':<8}{'Mode':<13}{'Secs':>7}  {'Result':<44}{'Tokens'}")
    print("-" * 105)

    rows = []
    for model in MODELS:
        plan = [("tiny", "Return ONLY JSON.", 'Return exactly {"ok": true}', "grpc")]
        plan += [("intake", INTAKE_AGENT_SYSTEM_PROMPT, INTAKE_TEXT, mode) for mode in MODES]
        for pname, system, user, mode in plan:
            secs, result, tokens = call(model, system, user, mode)
            rows.append((model, pname, mode, secs, result))
            print(f"{model:<24}{pname:<8}{mode:<13}{secs:>7.1f}  {result:<44}{tokens}", flush=True)
            time.sleep(2)

    print("\n" + "=" * 105)
    print("WHAT THIS MEANS")
    for model in MODELS:
        mine = {(r[1], r[2]): r for r in rows if r[0] == model}
        tiny = mine.get(("tiny", "grpc"))
        g = mine.get(("intake", "grpc"))
        gt = mine.get(("intake", "grpc+thread"))
        rs = mine.get(("intake", "rest"))
        print(f"\n  {model}")
        if any(x and "429" in x[4] for x in (tiny, g, gt, rs)):
            print("    429 quota hit -> wait 1 minute and rerun this script.")
            continue

        def ok(x):
            return x is not None and x[4] == "OK"

        if ok(tiny):
            print(f"    tiny prompt: {tiny[3]:.1f}s")
        if ok(g):
            print(f"    real Intake prompt, plain grpc: {g[3]:.1f}s")
        if ok(g) and ok(tiny) and g[3] > 4 * max(tiny[3], 0.5):
            print("    -> The REAL Intake prompt is much slower than tiny: the prompt/answer is too big. Slim the Intake (Step 5).")
        if ok(g) and gt is not None and (not ok(gt) or gt[3] > 3 * max(g[3], 1.0)):
            print("    -> Plain call is fast but the pipeline-style call (thread) is slow/fails: the THREAD way is the problem.")
        if ok(g) and ok(rs) and g[3] > 2 * rs[3]:
            print("    -> REST is clearly faster than grpc: use transport='rest'.")
        if ok(g) and ok(gt) and ok(rs) and max(g[3], gt[3], rs[3]) < 8:
            print("    -> All 3 ways are fast. Then the 10s timeouts came from something else (quota/queue at that moment).")
        if not ok(g) and not ok(gt) and not ok(rs):
            print("    -> Real Intake prompt fails in all 3 ways: see Result column.")
    print("=" * 105)


if __name__ == "__main__":
    main()