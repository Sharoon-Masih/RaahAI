#!/usr/bin/env python3
# scripts/check_models.py
# ============================================================
# Shows which Gemini models your API key can really USE.
#   "listed"  = Google shows the name in the list (NOT enough)
#   "works"   = a real tiny call succeeded (this is what matters)
# Sends ONE tiny request per model, then recommends main + backup.
#
# RUN (project root):   python scripts/check_models.py
# If you see 429, wait 1 minute and run again.
# ============================================================

from __future__ import annotations

import os
import time
from pathlib import Path

from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent.parent.parent.parent / ".env")

import google.generativeai as genai  # noqa: E402

KEY = os.getenv("GEMINI_API_KEY")
TIMEOUT = 30
SKIP_WORDS = ("image", "tts", "audio", "live", "embed", "imagen", "veo", "robotics", "computer", "aqa", "native")
MAX_TESTS = 8


def classify(exc: Exception) -> str:
    s = str(exc)
    if "404" in s or "NOT_FOUND" in s or "no longer available" in s:
        return "NOT USABLE (404: removed / not for your key)"
    if "429" in s or "RESOURCE_EXHAUSTED" in s:
        return "QUOTA (429: wait 1 minute, or limit is very low)"
    if "403" in s or "PERMISSION" in s:
        return "KEY PROBLEM (403)"
    if "Deadline" in type(exc).__name__ or "Timeout" in type(exc).__name__:
        return f"TOO SLOW (no answer in {TIMEOUT}s)"
    return f"{type(exc).__name__}: {s[:60]}"


def main() -> None:
    if not KEY:
        print("GEMINI_API_KEY missing in .env")
        return
    genai.configure(api_key=KEY)

    print("STEP 1: models Google LISTS for your key (flash family)\n")
    try:
        listed = sorted(
            m.name.replace("models/", "")
            for m in genai.list_models()
            if "generateContent" in m.supported_generation_methods
            and "gemini" in m.name
            and "flash" in m.name
            and not any(w in m.name for w in SKIP_WORDS)
        )
    except Exception as exc:
        print(f"list_models failed: {type(exc).__name__}: {str(exc)[:150]}")
        return
    for n in listed:
        print(f"  - {n}")

    # lite models first (they are the fastest/cheapest), then the rest
    to_test = sorted(listed, key=lambda n: (0 if "lite" in n else 1, n))[:MAX_TESTS]

    print(f"\nSTEP 2: real test call on {len(to_test)} model(s) (1 tiny request each)\n")
    print(f"  {'Model':<34}{'Secs':>6}   Result")
    print("  " + "-" * 78)
    works = []
    for name in to_test:
        model = genai.GenerativeModel(
            model_name=name,
            system_instruction="Return ONLY JSON.",
            generation_config=genai.GenerationConfig(temperature=0.1, response_mime_type="application/json"),
        )
        t0 = time.perf_counter()
        try:
            r = model.generate_content('Return exactly {"ok": true}', request_options={"timeout": TIMEOUT})
            secs = time.perf_counter() - t0
            try:
                _ = r.text
                works.append((name, secs))
                print(f"  {name:<34}{secs:>6.1f}   WORKS", flush=True)
            except ValueError:
                print(f"  {name:<34}{secs:>6.1f}   EMPTY ANSWER", flush=True)
        except Exception as exc:
            secs = time.perf_counter() - t0
            print(f"  {name:<34}{secs:>6.1f}   {classify(exc)}", flush=True)
        time.sleep(1)

    print("\n" + "=" * 80)
    print("RECOMMENDATION")
    if not works:
        print("  No model worked. Read the Result column above (429 = wait, 403 = key, TOO SLOW = network).")
        return
    works.sort(key=lambda x: x[1])
    lite = [w for w in works if "lite" in w[0]]
    main_model = (lite or works)[0]
    backup = next((w for w in works if w[0] != main_model[0]), None)
    print(f"  MAIN   : {main_model[0]}  ({main_model[1]:.1f}s)   -> put in .env:  GEMINI_MODEL={main_model[0]}")
    if backup:
        print(f"  BACKUP : {backup[0]}  ({backup[1]:.1f}s)")
    else:
        print("  BACKUP : none worked besides the main model")
    print("  Do NOT use any model marked NOT USABLE, even if it is in the list.")
    print("=" * 80)


if __name__ == "__main__":
    main()