#!/usr/bin/env python3
# scripts/seed_ngo_data.py
# ============================================================
# Puts a realistic, connected DEMO data set into your real Firestore so
# the dashboard has proper data to show:
#
#   * NGO account  : abc@ngo.org / password123  (Firebase Auth + ngos doc)
#   * 11 volunteers (Karachi, Lahore, Islamabad, Hyderabad, Dadu, Multan)
#   * 15 cases/applications (all statuses, all crisis types, 4 languages)
#   * dispatch_logs for every dispatched case
#
# Every document is tagged is_seed_data=true so you can remove ONLY the
# demo data later with --clean. Re-running is safe (same IDs, no duplicates).
#
# It reuses YOUR code: CaseObject, TraceObject, firebase_service.upsert_case,
# write_dispatch_log, the severity scoring function and dedup hash.
#
# USAGE (project root, venv active):
#   python scripts/seed_ngo_data.py                 # create / refresh demo data
#   python scripts/seed_ngo_data.py --clean         # delete ONLY the demo data
#   python scripts/seed_ngo_data.py --ngo-id XYZ    # force a specific ngo_id
#   python scripts/seed_ngo_data.py --no-auth       # skip Firebase Auth user
#
# NOTE: password123 is for local/dev/demo only. Change it before any public demo.
# ============================================================

from __future__ import annotations

import argparse
import asyncio
import sys
import uuid
from collections import Counter
from datetime import datetime, timedelta, timezone
from pathlib import Path

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
load_dotenv(ROOT / ".env")

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

from backend.config import settings  # noqa: E402
from backend.services import firebase_service  # noqa: E402
from backend.services.pipeline import compute_dedup_hash  # noqa: E402
from agents.severity_impact.agent import (  # noqa: E402
    _BASE_SCORES,
    _deterministic_score_and_impact,
    _level_from_score,
)
from shared.schemas import (  # noqa: E402
    CaseObject,
    SeverityLevel,
    TimeSensitivity,
    TraceObject,
)

NGO_EMAIL = "abc@ngo.org"
NGO_PASSWORD = "password123"
NGO_NAME = "ABC Relief Foundation (Demo)"
SEED_TAG = "raahai_demo_seed"
NS = uuid.UUID("6f1c2a3e-8b1d-4c55-9a47-2d6a0c5e7b11")  # fixed -> same IDs every run

# ── Volunteers ───────────────────────────────────────────────
# id, name, city, area, lat, lng, skills, languages   (coordinates are approximate)
VOLUNTEER_ROWS = [
    ("V-KHI-01", "Ayesha Khan", "Karachi", "Gulshan-e-Iqbal, Karachi", 24.9215, 67.0953, ["food relief", "child welfare"], ["Urdu", "English"]),
    ("V-KHI-02", "Bilal Ahmed", "Karachi", "North Nazimabad, Karachi", 24.9400, 67.0400, ["medical support", "hospital liaison"], ["Urdu", "English"]),
    ("V-KHI-03", "Sana Malik", "Karachi", "Korangi, Karachi", 24.8301, 67.1264, ["food relief"], ["Urdu", "Sindhi"]),
    ("V-KHI-04", "Hamza Siddiqui", "Karachi", "Malir, Karachi", 24.8935, 67.1822, ["education support"], ["Urdu", "English"]),
    ("V-LHE-01", "Usman Tariq", "Lahore", "Johar Town, Lahore", 31.4697, 74.2728, ["medical support"], ["Urdu", "Punjabi", "English"]),
    ("V-LHE-02", "Maryam Iqbal", "Lahore", "Model Town, Lahore", 31.4825, 74.3265, ["education support", "child welfare"], ["Urdu", "Punjabi"]),
    ("V-LHE-03", "Zain Abbas", "Lahore", "Gulberg, Lahore", 31.5204, 74.3587, ["food relief"], ["Urdu", "English"]),
    ("V-ISB-01", "Hira Nawaz", "Islamabad", "G-9, Islamabad", 33.6900, 73.0000, ["emergency cash", "rent mediation"], ["Urdu", "English"]),
    ("V-HYD-01", "Kashif Memon", "Hyderabad", "Latifabad, Hyderabad", 25.3700, 68.3500, ["food relief", "elderly care"], ["Urdu", "Sindhi"]),
    ("V-DADU-01", "Ghulam Murtaza", "Dadu", "Dadu city, Sindh", 26.7319, 67.7750, ["flood relief", "shelter"], ["Urdu", "Sindhi"]),
    ("V-MUX-01", "Rabia Anwar", "Multan", "Cantt, Multan", 30.1798, 71.4753, ["flood relief", "food relief"], ["Urdu", "Punjabi"]),
]

# ── Scenarios (applicants / applications) ────────────────────
DEFAULTS = dict(
    phone=None, medical=False, children=False, lang="english", validation="VALID",
    status="DISPATCHED", vol=None, stage="dispatch_agent", source="web_form",
    reasons=["All required fields present", "Description matches the selected crisis type"],
    fraud=[], insight=None, delay=None, plan=None, resource=None, profile=None,
    risk="medium", scored=True, english=None, hours=3,
)


def sc(**kw) -> dict:
    d = dict(DEFAULTS)
    d.update(kw)
    return d


SCENARIOS = [
    sc(key="khi_food_bareera", name="Bareera Bibi", phone="+92-300-1000001", city="Karachi", crisis="food", family=7, income=0,
       children=True, lang="roman_urdu", vol="V-KHI-01", days=1, source="flutter_app", risk="high",
       original="Mera naam Bareera hai. Hum Karachi mein rehte hain. 6 bachay hain, 5 din se khana nahi mila. Phone: {phone}. Gulshan e Iqbal area.",
       english="My name is Bareera. We live in Karachi. We have 6 children and have had no food for 5 days. Gulshan-e-Iqbal area.",
       insight="Six children without food for 5 days and zero income: immediate starvation risk.",
       delay="If not reached today the children may go another day without food and risk acute malnutrition.",
       plan="1. Call the family to confirm the Gulshan-e-Iqbal address.\n2. Deliver a 1-month ration pack today.\n3. Re-check on the family after 48 hours.",
       resource="1-month ration pack for 8 people", profile="Female volunteer, Urdu speaking, child welfare experience"),
    sc(key="lhe_medical_irshad", name="Mohammad Irshad", phone="+92-321-1000002", city="Lahore", crisis="medical", family=5, income=0,
       children=True, medical=True, vol="V-LHE-01", days=2, hours=6, risk="high",
       original="Name: Mohammad Irshad. Location: Lahore, Johar Town. Phone: {phone}. My father needs dialysis twice a week but we cannot afford it. Income: Rs 0. Family size 5 including 2 children.",
       insight="Father needs regular dialysis and the family has no income: life-threatening if sessions are missed.",
       delay="Missing the next dialysis session can cause serious complications within days.",
       plan="1. Confirm the hospital and next dialysis date.\n2. Arrange funds for the next 4 sessions.\n3. Connect the family with a dialysis welfare programme.",
       resource="PKR 40,000 for 4 dialysis sessions", profile="Volunteer with medical / hospital liaison experience"),
    sc(key="dadu_flood_ghulam", name="Ghulam Rasool", phone="+92-333-1000003", city="Dadu", crisis="flood_relief", family=8, income=0,
       children=True, lang="urdu", vol="V-DADU-01", days=3, risk="high",
       original="میرا نام غلام رسول ہے۔ ہم دادو میں رہتے ہیں۔ رات سیلاب کا پانی ہمارا کچا گھر بہا لے گیا۔ ہم آٹھ افراد کھلے آسمان تلے ہیں، بچے بھی ساتھ ہیں۔ فون: {phone}",
       english="My name is Ghulam Rasool. We live in Dadu. Last night flood water destroyed our mud house. Eight of us, including children, are out in the open.",
       insight="Home destroyed by flood, 8 people incl. children exposed to the elements, no income.",
       delay="Without shelter and food the family faces exposure and disease risk within 24 hours.",
       plan="1. Deliver family-sized tents and blankets today.\n2. Provide a 5-day dry ration pack.\n3. Register the family for the relief camp list.",
       resource="2 family tents, 8 blankets, 5-day dry ration", profile="Volunteer based in Sindh, Sindhi/Urdu speaking, flood relief experience"),
    sc(key="khi_edu_zainab", name="Zainab Fatima", phone="+92-345-1000004", city="Karachi", crisis="education", family=3, income=25000,
       vol="V-KHI-04", days=4, hours=2, risk="low", source="staff_entry",
       original="I am a college student in Karachi (Malir). I cannot pay my semester fees of PKR 45,000. My family of 3 earns PKR 25,000 a month. Phone: {phone}",
       insight="Education fee gap with a stable household income: important but not life-threatening.",
       delay="She may miss the fee deadline and lose the semester, but there is no immediate safety risk.",
       plan="1. Verify fee challan and deadline.\n2. Request partial fee support from the education fund.",
       resource="PKR 45,000 semester fee support", profile="Volunteer with education support experience"),
    sc(key="isb_cash_tariq", name="Tariq Mehmood", phone="+92-312-1000005", city="Islamabad", crisis="emergency_cash", family=3, income=12000,
       lang="mixed", vol="V-ISB-01", days=2, hours=9, risk="medium",
       original="Bijli ka bill aur kiraya due hai, landlord ghar khali karwa raha hai. Islamabad G-10, family of 3, salary 12000. Phone {phone}",
       english="Electricity bill and rent are overdue and the landlord is evicting us. Islamabad G-10, family of 3, salary PKR 12,000.",
       insight="Eviction risk from unpaid rent and bills with a low but non-zero income.",
       delay="Eviction within days would leave the family without shelter.",
       plan="1. Contact landlord to request a short extension.\n2. Provide one-time rent and utility support.",
       resource="PKR 28,000 (rent + electricity)", profile="Volunteer able to mediate with landlords"),
    sc(key="psh_food_naseem", name="Naseem Bibi", phone="+92-315-1000006", city="Peshawar", crisis="food", family=6, income=4000,
       children=True, status="PENDING_MANUAL", vol="NONE", days=1, hours=8, risk="high",
       original="We are 6 people in Peshawar, husband lost his job, 4 children, income about 4000 rupees. We have very little food left. Phone: {phone}",
       insight="Large family with children and almost no income; no volunteer available in Peshawar.",
       delay="Food stocks will run out within days; manual assignment is needed.",
       plan="1. Manually find a partner volunteer in Peshawar.\n2. Send a ration pack.",
       resource="1-month ration pack for 6 people", profile="Volunteer based in Peshawar"),
    sc(key="qta_medical_zubaida", name="Zubaida", phone=None, city="Quetta", crisis="medical", family=3, income=10000,
       children=True, medical=True, lang="roman_urdu", validation="NEED_MORE_INFO", status="PENDING_MANUAL", vol=None,
       days=2, hours=1, risk="high",
       reasons=["Missing contact phone number", "Application is otherwise consistent and medically urgent"],
       original="Main Quetta mein rehti hoon, beva hoon aur meri insulin khatam ho gayi hai. Paise nahi hain. Do bachay hain.",
       english="I live in Quetta, I am a widow and my insulin has run out. I have no money. I have two children.",
       insight="Medication has run out and there is no contact number: urgent but cannot be dispatched without verification.",
       delay="Without insulin her condition can become critical within a day.",
       plan="1. Find a way to contact the applicant (no phone given).\n2. Arrange insulin and a pharmacy credit.",
       resource="Insulin supply + PKR 5,000", profile="Female volunteer, Urdu speaking, medical knowledge"),
    sc(key="min_need_help", name=None, phone="+92-300-1000008", city=None, crisis=None, family=1, income=0, lang="english",
       validation="NEED_MORE_INFO", status="PENDING_MANUAL", vol=None, days=0, hours=5, risk="unknown", source="staff_entry",
       reasons=["Missing crisis type and location", "Description too short to classify"],
       original="Need help. {phone}", english="Need help.",
       insight="Too little information to classify; needs a human follow-up call.",
       delay="Unknown.", plan="1. Call the applicant to collect name, location and need.",
       resource="To be decided after contact", profile="Any available volunteer"),
    sc(key="bad_gibberish", name=None, phone=None, city=None, crisis=None, family=1, income=0, lang=None, validation="INVALID",
       status="FAILED", vol=None, days=5, hours=4, scored=False,
       reasons=["Description is gibberish / test data"], fraud=["gibberish_description", "no_contact_details"],
       original="asdfasdf 123 ??? ;;; zxcvzxcv", english="asdfasdf 123 ??? ;;; zxcvzxcv"),
    sc(key="bad_spam_johndoe", name="John Doe (Test)", phone="+92-300-1000010", city="Lahore", crisis="medical", family=4, income=15000,
       validation="INVALID", status="FAILED", vol=None, days=6, hours=2, scored=False,
       reasons=["Duplicate submissions from the same phone number"], fraud=["duplicate_submission_same_phone", "test_name"],
       original="Emergency medical help needed.", english="Emergency medical help needed."),
    sc(key="mux_flood_rizwan", name="Rizwan Ali", phone="+92-306-1000011", city="Multan", crisis="flood_relief", family=5, income=3000,
       children=True, status="PROCESSING", stage="validation_agent", vol=None, days=0, hours=1, scored=False,
       original="Our village near Multan is flooded and we moved to a relief camp. 3 children. We need food and blankets. Phone: {phone}"),
    sc(key="hyd_food_hajra", name="Hajra Bibi", phone="+92-302-1000012", city="Hyderabad", crisis="food", family=1, income=0,
       lang="roman_urdu", vol="V-HYD-01", days=7, hours=5, risk="high",
       original="Main Hyderabad Latifabad mein akeli rehti hoon, umar 70 saal. Koi kamane wala nahi, 3 din se sirf chai pi hai. Phone: {phone}",
       english="I live alone in Latifabad, Hyderabad, I am 70 years old. Nobody earns for me and I have only had tea for 3 days.",
       insight="Elderly woman living alone with no income and no food for 3 days.",
       delay="Prolonged hunger at her age can quickly become a medical emergency.",
       plan="1. Visit today with a ration pack.\n2. Check her health and arrange a follow-up visit.",
       resource="1-month ration pack for 1 person", profile="Volunteer with elderly care experience"),
    sc(key="khi_medical_imran", name="Imran Qureshi", phone="+92-333-1000013", city="Karachi", crisis="medical", family=4, income=15000,
       children=True, medical=True, vol="V-KHI-02", days=0, hours=2, risk="high",
       original="My wife has a heart surgery scheduled tomorrow at a Karachi hospital and we are short PKR 80,000. We have two children. Income PKR 15,000. North Nazimabad. Phone: {phone}",
       insight="Surgery scheduled tomorrow with an 80,000 PKR funding gap.",
       delay="If funds are not arranged by tomorrow the surgery will be postponed, risking the patient's life.",
       plan="1. Confirm the hospital and surgery slot.\n2. Arrange PKR 80,000 through the medical emergency fund.\n3. Stay in touch until the surgery is done.",
       resource="PKR 80,000 for surgery", profile="Volunteer with hospital liaison experience"),
    sc(key="lhe_edu_sadia", name="Sadia Noor", phone="+92-324-1000014", city="Lahore", crisis="education", family=6, income=9000,
       children=True, vol="V-LHE-02", days=9, hours=3, risk="medium",
       original="Two of my children may be removed from school for unpaid fees (PKR 18,000). Income PKR 9000, family of 6. Lahore Model Town. Phone: {phone}",
       insight="Two children at risk of leaving school; low income and a large family.",
       delay="Children may be removed from school within a week.",
       plan="1. Verify the unpaid fee statement.\n2. Pay the fee gap and request a payment plan.",
       resource="PKR 18,000 school fee support", profile="Volunteer with education support experience"),
    sc(key="khi_food_farhan_new", name="Farhan Siddiqui", phone="+92-301-1000015", city="Karachi", crisis="food", family=5, income=0,
       children=True, validation=None, status="PENDING", stage="INTAKE_COMPLETE", vol=None, days=0, hours=0, scored=False,
       original="Family of 5 in Korangi, Karachi. Father unemployed for 2 months. We need ration. Phone: {phone}"),
]

TRACE_ORDER = ["IntakeAgent", "ValidationAgent", "SeverityImpactAgent", "ActionAgent", "DispatchAgent"]


# ── Helpers ──────────────────────────────────────────────────
def raw_phone(p: str | None) -> str:
    return "" if not p else "0" + p[4:].replace("-", "")


def build_case(s: dict, ngo_id: str, vols: dict, now: datetime):
    created = now - timedelta(days=s["days"], hours=s["hours"])
    cid = str(uuid.uuid5(NS, f"{ngo_id}:{s['key']}"))
    original = s["original"].format(phone=raw_phone(s["phone"]))
    english = s["english"] or original

    case = CaseObject(
        case_id=cid,
        applicant_name=s["name"],
        phone=s["phone"],
        location_normalized=s["city"],
        crisis_type=s["crisis"],
        family_size=s["family"],
        income_monthly=s["income"],
        has_children=s["children"],
        medical_emergency=s["medical"],
        language_detected=s["lang"],
        description_original=original,
        description_en=english,
        validation_status=s["validation"],
        validation_reasons=list(s["reasons"]) if s["validation"] else [],
        fraud_signals=list(s["fraud"]),
        dispatch_status=s["status"],
        pipeline_stage=s["stage"],
        submission_source=s["source"],
        assigned_ngo_id=ngo_id,
        stage_errors=[],
    )
    case.dedup_hash = compute_dedup_hash(case.phone, case.crisis_type, case.description_original)

    rejected = s["status"] == "FAILED"
    score = level = ts = None
    additions: list = []
    if s["scored"]:
        if rejected:
            score, level, ts = 0.0, SeverityLevel.LOW, TimeSensitivity.THIS_WEEK
        else:
            score, additions, ts = _deterministic_score_and_impact(case)
            level = _level_from_score(score)
        case.severity_score = score
        case.severity_level = level
        case.time_sensitivity = ts
        case.scoring_breakdown = {
            "base_score": _BASE_SCORES.get(str(s["crisis"]), 4.0),
            "additions": additions,
            "final_score": score,
        }
        case.compound_crisis_detected = bool(s["medical"] and s["income"] == 0)
        case.key_insight = s["insight"] or ("Case is INVALID or FAILED - severity/impact not scored." if rejected else None)
        case.delay_consequence = s["delay"]
        case.location_risk_factor = s["risk"]
        if not rejected:
            case.action_plan = s["plan"]
            case.resource_request = s["resource"]
            case.volunteer_profile_request = s["profile"]

    vol = vols.get(s["vol"]) if s["vol"] and s["vol"] != "NONE" else None
    ticket = None
    sms = None
    if s["status"] in ("DISPATCHED", "PENDING_MANUAL", "FAILED"):
        ticket = f"TKT-{int(created.timestamp())}-{cid.replace('-', '')[:6].upper()}"
        case.ticket_id = ticket
    if s["status"] == "DISPATCHED" and vol:
        case.volunteer_assigned = vol["name"]
        first = (s["name"] or "").split(" ")[0]
        sms = f"Assalam o Alaikum {first}! Aapki application accept ho gayi. Volunteer {vol['name']} aa rahe hain. Ticket: {ticket}. RaahAI Team."
        case.sms_draft = sms
    elif s["vol"] == "NONE":
        case.volunteer_assigned = "NO_VOLUNTEER_FOUND"

    # Agent trace (one entry per stage that really ran)
    stage_done = {"INTAKE_COMPLETE": 1, "validation_agent": 2}.get(s["stage"], 5)
    t = created
    for i, agent in enumerate(TRACE_ORDER[:stage_done]):
        t = t + timedelta(seconds=2 + i)
        skipped = rejected and agent in ("SeverityImpactAgent", "ActionAgent", "DispatchAgent")
        if agent == "IntakeAgent":
            action, why = "RAW_INPUT_PARSED", f"Extracted crisis={s['crisis']}, city={s['city']}, family={s['family']}."
            out = f"{s['crisis'] or 'unclassified'} case, family of {s['family']}, {s['city'] or 'unknown location'}"
        elif agent == "ValidationAgent":
            action, why = f"Case validated: {s['validation']}", f"Reasons: {s['reasons']}. Fraud signals: {s['fraud']}."
            out = f"Status: {s['validation']}. Case proceeds: {s['validation'] != 'INVALID'}."
        elif skipped:
            action, why, out = "SKIPPED", "Case is INVALID or FAILED.", "Skipped."
        elif agent == "SeverityImpactAgent":
            action, why = f"Severity: {score}/10 ({val(level)}) | TS: {val(ts)}", s["insight"] or ""
            out = f"Score: {score}. Level: {val(level)}. TS: {val(ts)}."
        elif agent == "ActionAgent":
            action, why, out = "Generated Action Plan", "Based on severity and crisis type.", "Action plan and resource request generated."
        else:
            if s["status"] == "DISPATCHED":
                action, why = "Full dispatch executed: DISPATCHED", f"Volunteer: {case.volunteer_assigned}. Ticket: {ticket}."
                out = f"DISPATCHED. Volunteer: {case.volunteer_assigned}. Ticket: {ticket}."
            else:
                action, why = "ROUTED_MANUAL_REVIEW", "Needs human review (no volunteer or missing information)."
                out = f"PENDING_MANUAL. Ticket: {ticket}."
        case.append_trace(TraceObject(
            agent=agent, timestamp=t.isoformat(), action=action, reasoning=why,
            tool_calls=["seed_data"], output_summary=out,
        ))

    log = None
    if s["status"] == "DISPATCHED" and vol:
        log = {
            "case_id": cid, "ticket_id": ticket, "volunteer_id": vol["id"], "volunteer_name": vol["name"],
            "severity_score": score, "severity_level": val(level), "time_sensitivity": val(ts),
            "crisis_type": s["crisis"], "dispatched_at": (created + timedelta(minutes=5)).isoformat(),
            "sms_draft": sms, "action_summary": f"Volunteer {vol['name']} assigned for {s['crisis']} case in {s['city']}.",
            "volunteer_instruction": f"Visit the applicant in {s['city']} for the {s['crisis']} case. Ticket: {ticket}.",
            "assigned_ngo_id": ngo_id, "is_seed_data": True, "seed_tag": SEED_TAG,
        }
    return case, created, log


def val(x):
    return getattr(x, "value", x)


def sheet_tab(case) -> str:
    st = str(val(case.dispatch_status))
    if st == "FAILED":
        return "rejected"
    if st == "PENDING_MANUAL":
        return "needs_review"
    if st in ("PENDING", "PROCESSING"):
        return "in progress (not yet routed)"
    if (case.severity_level and val(case.severity_level) in ("HIGH", "CRITICAL")) or (
        case.time_sensitivity and val(case.time_sensitivity) in ("IMMEDIATE", "TODAY")
    ):
        return "high_priority"
    return "low_priority"


def ensure_auth_user() -> tuple[str | None, str]:
    try:
        from firebase_admin import auth

        try:
            u = auth.get_user_by_email(NGO_EMAIL)
            auth.update_user(u.uid, password=NGO_PASSWORD, display_name=NGO_NAME)
            return u.uid, "Auth user already existed; password set to the demo value"
        except auth.UserNotFoundError:
            u = auth.create_user(email=NGO_EMAIL, password=NGO_PASSWORD, display_name=NGO_NAME, email_verified=True)
            return u.uid, "Auth user created"
    except Exception as exc:
        return None, f"Auth user NOT created ({type(exc).__name__}: {str(exc)[:120]})"


def resolve_ngo(db, forced: str | None, uid: str | None) -> tuple[str, bool, str]:
    """returns (ngo_id, doc_already_existed, how)"""
    if forced:
        existing = db.collection(settings.COLLECTION_NGOS).document(forced).get().exists
        return forced, existing, "from --ngo-id"
    found = list(db.collection(settings.COLLECTION_NGOS).where("email", "==", NGO_EMAIL).limit(1).stream())
    if found:
        return found[0].id, True, "existing ngos document with this email"
    if uid:
        return uid, False, "Firebase Auth uid"
    return "abc-ngo", False, "default slug (Auth user not created)"


async def backdate(db, case_id: str, created: datetime) -> list[str]:
    doc = await firebase_service.get_case(case_id)
    if not doc:
        return []
    patch = {}
    for key in ("created_at", "updated_at", "timestamp"):
        cur = doc.get(key)
        if isinstance(cur, str):
            patch[key] = created.isoformat()
        elif isinstance(cur, datetime):
            patch[key] = created
    if patch:
        db.collection(settings.COLLECTION_CASES).document(case_id).set(patch, merge=True)
    return sorted(k for k in doc if k.endswith("_at") or "time" in k.lower())


def clean(db, yes: bool) -> None:
    targets = [settings.COLLECTION_CASES, settings.COLLECTION_VOLUNTEERS, settings.COLLECTION_DISPATCH_LOGS, settings.COLLECTION_NGOS]
    found = {}
    for coll in targets:
        found[coll] = list(db.collection(coll).where("is_seed_data", "==", True).stream())
    print("Demo documents found:")
    for coll, docs in found.items():
        print(f"  {coll:<16}: {len(docs)}")
    if not any(found.values()):
        print("Nothing to delete.")
        return
    if not yes and input("Delete ONLY these demo documents? Type 'yes': ").strip().lower() != "yes":
        print("Aborted.")
        return
    for docs in found.values():
        for d in docs:
            d.reference.delete()
    print("Deleted. (The Firebase Auth user is not deleted; remove it in the Firebase console if you want.)")


async def main(args) -> None:
    firebase_service.initialize_firebase()
    db = firebase_service.get_db()
    if args.clean:
        clean(db, args.yes)
        return

    print("=" * 74)
    print("  RaahAI demo data seeding")
    print("=" * 74)

    uid, auth_msg = (None, "skipped (--no-auth)") if args.no_auth else ensure_auth_user()
    print(f"  Auth        : {auth_msg}")
    ngo_id, existed, how = resolve_ngo(db, args.ngo_id, uid)
    print(f"  ngo_id      : {ngo_id}   ({how})")

    now = datetime.now(timezone.utc)
    ngo_doc = {
        "ngo_id": ngo_id, "id": ngo_id, "email": NGO_EMAIL, "contact_email": NGO_EMAIL, "name": NGO_NAME,
        "city": "Karachi", "focus_areas": ["food", "medical", "education", "emergency_cash", "flood_relief"],
        "is_active": True,
    }
    if uid:
        ngo_doc["uid"] = uid
    if not existed:  # never flag a real, pre-existing NGO as demo data
        ngo_doc.update({"created_at": now.isoformat(), "is_seed_data": True, "seed_tag": SEED_TAG})
    db.collection(settings.COLLECTION_NGOS).document(ngo_id).set(ngo_doc, merge=True)

    assigned = {s["vol"] for s in SCENARIOS if s["status"] == "DISPATCHED" and s["vol"]}
    vols = {}
    for i, (vid, name, city, area, lat, lng, skills, langs) in enumerate(VOLUNTEER_ROWS, 1):
        doc = {
            "id": vid, "volunteer_id": vid, "name": name, "city": city, "area": area, "location": area,
            "lat": lat, "lng": lng, "is_available": vid not in assigned, "active_cases": 1 if vid in assigned else 0,
            "phone": f"+92-345-200{i:04d}", "skills": skills, "languages": langs,
            "ngo_id": ngo_id, "assigned_ngo_id": ngo_id, "created_at": now.isoformat(),
            "is_seed_data": True, "seed_tag": SEED_TAG,
        }
        db.collection(settings.COLLECTION_VOLUNTEERS).document(vid).set(doc)
        vols[vid] = doc
    print(f"  Volunteers  : {len(vols)} written ({sum(1 for v in vols.values() if v['is_available'])} available)")

    built = []
    time_fields: set[str] = set()
    for s in SCENARIOS:
        try:
            case, created, log = build_case(s, ngo_id, vols, now)
        except Exception as exc:
            print(f"\n  [ERROR] Could not build case '{s['key']}': {type(exc).__name__}: {exc}")
            print("          Your CaseObject schema differs from what this script assumes.")
            print("          Open shared/schemas.py and fix the field names in build_case().")
            return
        await firebase_service.upsert_case(case.to_firestore_dict())
        await firebase_service.update_case_fields(case.case_id, {"is_seed_data": True, "seed_tag": SEED_TAG})
        time_fields.update(await backdate(db, case.case_id, created))
        if log:
            await firebase_service.write_dispatch_log(log["ticket_id"], log)
        built.append(case)
    print(f"  Cases       : {len(built)} written")
    print(f"  Time fields found on case documents: {sorted(time_fields) or 'none (dashboard date charts may need created_at)'}")

    # ── Read back to prove it is really in the DB ──
    in_db = list(
        db.collection(settings.COLLECTION_CASES)
        .where("is_seed_data", "==", True)
        .where("assigned_ngo_id", "==", ngo_id)
        .stream()
    )
    vol_db = list(db.collection(settings.COLLECTION_VOLUNTEERS).where("is_seed_data", "==", True).stream())
    print("\n" + "=" * 74)
    print("  READBACK FROM FIRESTORE")
    print("=" * 74)
    print(f"  cases      : {len(in_db)} / {len(built)} found {'[OK]' if len(in_db) == len(built) else '[PROBLEM]'}")
    print(f"  volunteers : {len(vol_db)} / {len(vols)} found {'[OK]' if len(vol_db) == len(vols) else '[PROBLEM]'}")

    print("\n" + "=" * 74)
    print("  EXPECTED DASHBOARD NUMBERS (use these as the ground truth)")
    print("=" * 74)
    for title, counter in (
        ("dispatch_status", Counter(str(val(c.dispatch_status)) for c in built)),
        ("sheet tab", Counter(sheet_tab(c) for c in built)),
        ("severity_level", Counter(str(val(c.severity_level)) for c in built if c.severity_level)),
        ("crisis_type", Counter(str(val(c.crisis_type)) for c in built if c.crisis_type)),
        ("city", Counter(c.location_normalized for c in built if c.location_normalized)),
        ("language", Counter(str(val(c.language_detected)) for c in built if c.language_detected)),
    ):
        print(f"  {title:<16}: {dict(counter)}")
    print(f"  total cases     : {len(built)}")
    print(f"  volunteers      : {len(vols)} total, {sum(1 for v in vols.values() if v['is_available'])} available")
    scored = [c.severity_score for c in built if c.severity_score is not None]
    if scored:
        print(f"  avg severity    : {sum(scored) / len(scored):.2f} (over {len(scored)} scored cases)")

    print("\n" + "=" * 74)
    print("  LOGIN FOR THE DASHBOARD")
    print("=" * 74)
    print(f"  email    : {NGO_EMAIL}")
    print(f"  password : {NGO_PASSWORD}")
    print(f"  ngo_id   : {ngo_id}   (apply form link param: ?ngo_id={ngo_id})")
    print("  Remove demo data later:  python scripts/seed_ngo_data.py --clean")
    print("=" * 74)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="Seed demo NGO data into Firestore")
    ap.add_argument("--clean", action="store_true", help="delete ONLY documents tagged is_seed_data=true")
    ap.add_argument("--ngo-id", default=None, help="force a specific ngo_id")
    ap.add_argument("--no-auth", action="store_true", help="do not create the Firebase Auth user")
    ap.add_argument("--yes", action="store_true", help="skip the confirmation for --clean")
    asyncio.run(main(ap.parse_args()))