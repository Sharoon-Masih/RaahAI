#!/usr/bin/env python3
"""
backend/seed_db.py
============================================================
Mock Data Seeding Script for RaahAI Hackathon Demo.

FLAGS:
  --ngo-email EMAIL   Target NGO email (default: admin@saylani.org)
  --reset             Delete only is_seed=True documents before seeding
  --yes               Skip confirmation prompt
  --sheets            Mirror seeded cases into Google Sheets (default: off)

RULES:
  - Fake data only (obviously fake phones: 03000000001 - 03000000099).
  - Every seeded doc has is_seed=True. Never touches non-seed docs.
  - Idempotent: deterministic document IDs ensure re-running does not duplicate.
  - Prints Firebase project ID and requires confirmation (unless --yes).
============================================================
"""

from __future__ import annotations

import argparse
import asyncio
import os
import random
import sys
from datetime import datetime, timedelta, timezone
from typing import Optional

# Fix encoding on Windows
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

# Add project root to sys.path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from backend.config import settings
from backend.services.firebase_service import (
    initialize_firebase,
    get_db,
    get_ngo_by_email,
    write_ngo,
    hash_password,
)
from shared.schemas import (
    CaseObject,
    TraceObject,
    CrisisType,
    SeverityLevel,
    DispatchStatus,
    TimeSensitivity,
    ValidationStatus,
)

# ── SEED DATA CATALOGS ───────────────────────────────────────

NAMES = [
    "Fatima Bibi", "Ahmed Khan", "Zainab Noor", "Mohammad Ali", "Rukhsana Bano",
    "Usman Tariq", "Sara Khalid", "Bilal Raza", "Hina Javed", "Kamran Syed",
    "Ayesha Malik", "Omar Farooq", "Sana Iftikhar", "Hassan Nawaz", "Sadia Rehman",
    "Tariq Jameel", "Nadia Hussain", "Fahad Mustafa", "Khadija Shah", "Imran Abbas",
    "Nida Yasir", "Atif Aslam", "Mahira Khan", "Fawad Khan", "Sajal Aly",
    "Hamza Abbasi", "Maya Ali", "Danish Taimoor", "Ayeza Khan", "Sheheryar Munawar",
]

VOLUNTEER_CATALOG = [
    # ── Karachi (10 volunteers) ──
    {"id": "seed_vol_khi_01", "name": "Tariq Karachi", "location": "Gulshan-e-Iqbal, Karachi", "skills": ["Food Distribution", "Emergency Response"], "is_available": True},
    {"id": "seed_vol_khi_02", "name": "Asad Clifton", "location": "Clifton, Karachi", "skills": ["Medical Emergency", "First Aid"], "is_available": True},
    {"id": "seed_vol_khi_03", "name": "Bilal Korangi", "location": "Korangi, Karachi", "skills": ["Logistics", "Food Distribution"], "is_available": True},
    {"id": "seed_vol_khi_04", "name": "Zainab Nazimabad", "location": "Nazimabad, Karachi", "skills": ["Cash Assistance", "Education Support"], "is_available": True},
    {"id": "seed_vol_khi_05", "name": "Hamza Malir", "location": "Malir, Karachi", "skills": ["Disaster Relief", "Logistics"], "is_available": True},
    {"id": "seed_vol_khi_06", "name": "Nida Saddar", "location": "Saddar, Karachi", "skills": ["Medical Emergency"], "is_available": True},
    {"id": "seed_vol_khi_07", "name": "Suleman FB Area", "location": "Federal B Area, Karachi", "skills": ["Food Distribution"], "is_available": True},
    {"id": "seed_vol_khi_08", "name": "Farhan DHA", "location": "DHA Phase 5, Karachi", "skills": ["Logistics", "Transport"], "is_available": True},
    {"id": "seed_vol_khi_09", "name": "Rashid Lyari", "location": "Lyari, Karachi", "skills": ["Food Distribution"], "is_available": False},
    {"id": "seed_vol_khi_10", "name": "Amina Orangi", "location": "Orangi Town, Karachi", "skills": ["Medical Emergency"], "is_available": False},

    # ── Lahore (10 volunteers) ──
    {"id": "seed_vol_lhr_01", "name": "Bilal Lahore", "location": "Model Town, Lahore", "skills": ["Medical Emergency", "Transport"], "is_available": True},
    {"id": "seed_vol_lhr_02", "name": "Usman Johar Town", "location": "Johar Town, Lahore", "skills": ["Food Distribution"], "is_available": True},
    {"id": "seed_vol_lhr_03", "name": "Ayesha Gulberg", "location": "Gulberg III, Lahore", "skills": ["Education Support", "Cash Assistance"], "is_available": True},
    {"id": "seed_vol_lhr_04", "name": "Kashif DHA", "location": "DHA Phase 3, Lahore", "skills": ["Logistics", "Disaster Relief"], "is_available": True},
    {"id": "seed_vol_lhr_05", "name": "Hina Cantt", "location": "Lahore Cantt, Lahore", "skills": ["Medical Emergency"], "is_available": True},
    {"id": "seed_vol_lhr_06", "name": "Rizwan Faisal Town", "location": "Faisal Town, Lahore", "skills": ["Food Distribution", "First Aid"], "is_available": True},
    {"id": "seed_vol_lhr_07", "name": "Saad Shadman", "location": "Shadman, Lahore", "skills": ["Cash Assistance"], "is_available": True},
    {"id": "seed_vol_lhr_08", "name": "Maryam Iqbal Town", "location": "Allama Iqbal Town, Lahore", "skills": ["Education Support"], "is_available": True},
    {"id": "seed_vol_lhr_09", "name": "Waleed Anarkali", "location": "Anarkali, Lahore", "skills": ["Logistics"], "is_available": False},
    {"id": "seed_vol_lhr_10", "name": "Sadia Wapda Town", "location": "Wapda Town, Lahore", "skills": ["Medical Emergency"], "is_available": False},

    # ── Islamabad (10 volunteers) ──
    {"id": "seed_vol_isb_01", "name": "Kamran Islamabad", "location": "F-8/2, Islamabad", "skills": ["Medical Emergency", "Logistics"], "is_available": True},
    {"id": "seed_vol_isb_02", "name": "Zubair Blue Area", "location": "Blue Area, Islamabad", "skills": ["Cash Assistance"], "is_available": True},
    {"id": "seed_vol_isb_03", "name": "Mariam G-11", "location": "G-11/3, Islamabad", "skills": ["Food Distribution", "First Aid"], "is_available": True},
    {"id": "seed_vol_isb_04", "name": "Taimoor F-10", "location": "F-10 Markaz, Islamabad", "skills": ["Disaster Relief", "Transport"], "is_available": True},
    {"id": "seed_vol_isb_05", "name": "Sana I-8", "location": "I-8/4, Islamabad", "skills": ["Education Support"], "is_available": True},
    {"id": "seed_vol_isb_06", "name": "Adnan E-11", "location": "E-11, Islamabad", "skills": ["Logistics"], "is_available": True},
    {"id": "seed_vol_isb_07", "name": "Huma G-9", "location": "G-9 Karachi Company, Islamabad", "skills": ["Food Distribution"], "is_available": True},
    {"id": "seed_vol_isb_08", "name": "Omer Bahria", "location": "Bahria Town Phase 4, Islamabad", "skills": ["Medical Emergency"], "is_available": True},
    {"id": "seed_vol_isb_09", "name": "Khadija F-7", "location": "F-7/1, Islamabad", "skills": ["Cash Assistance"], "is_available": False},
    {"id": "seed_vol_isb_10", "name": "Daniyal Barakahu", "location": "Barakahu, Islamabad", "skills": ["Disaster Relief"], "is_available": False},
]

CASE_DEFINITIONS = [
    # ── 6 CRITICAL cases (~15%) ──
    {"idx": 1, "severity": SeverityLevel.CRITICAL, "score": 9.8, "ts": TimeSensitivity.IMMEDIATE, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Gulshan-e-Iqbal, Karachi", "vol": "Tariq Karachi", "urdu": "Mera naam Fatima hai. Hum Karachi mein rehte hain. 4 bachay hain, 2 din se khana nahi mila.", "en": "Fatima from Karachi. 4 children, no food for 2 days. Acute hunger emergency.", "val": ValidationStatus.VALID},
    {"idx": 2, "severity": SeverityLevel.CRITICAL, "score": 9.5, "ts": TimeSensitivity.IMMEDIATE, "crisis": CrisisType.MEDICAL, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Johar Town, Lahore", "vol": "Bilal Lahore", "urdu": "Walid ki tabiyat bohot kharab hai, oxygen cylinder khatam ho gaya hai. Urgent zaroorat hai.", "en": "Father critically ill, oxygen cylinder exhausted. Immediate hospital assistance needed.", "val": ValidationStatus.VALID},
    {"idx": 3, "severity": SeverityLevel.CRITICAL, "score": 9.2, "ts": TimeSensitivity.IMMEDIATE, "crisis": CrisisType.FLOOD_RELIEF, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Korangi, Karachi", "vol": "Bilal Korangi", "urdu": "Sailab ka paani ghar mein aagya hai, chhat pe bethay hain. Rescue karein.", "en": "Flood water entered house, family stranded on rooftop. Immediate rescue required.", "val": ValidationStatus.VALID},
    {"idx": 4, "severity": SeverityLevel.CRITICAL, "score": 9.0, "ts": TimeSensitivity.IMMEDIATE, "crisis": CrisisType.MEDICAL, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "F-8/2, Islamabad", "vol": "Kamran Islamabad", "urdu": "Bachi ko tez bukhar aur fits parh rahe hain. Paas koi dawai nahi.", "en": "Young child having high fever and seizures. No medication available.", "val": ValidationStatus.VALID},
    {"idx": 5, "severity": SeverityLevel.CRITICAL, "score": 8.8, "ts": TimeSensitivity.IMMEDIATE, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Model Town, Lahore", "vol": "Usman Johar Town", "urdu": "Bewa aurat hoon, 5 chhotay bachay bhookay hain. Ghar mein ata daal kuch nahi.", "en": "Widow with 5 young starving children. No flour or lentils at home.", "val": ValidationStatus.VALID},
    {"idx": 6, "severity": SeverityLevel.CRITICAL, "score": 8.5, "ts": TimeSensitivity.IMMEDIATE, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "G-11/3, Islamabad", "vol": "Mariam G-11", "urdu": "Hospital mein admission ke paise nahi, operation ruk gaya hai.", "en": "Emergency hospital admission money needed, surgical procedure halted.", "val": ValidationStatus.VALID},

    # ── 10 HIGH cases (~25%) ──
    {"idx": 7, "severity": SeverityLevel.HIGH, "score": 7.8, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Nazimabad, Karachi", "vol": "Zainab Nazimabad", "urdu": "Ghar mein rashan khatam hai, kal se faqa hai.", "en": "Ration exhausted, family facing starvation since yesterday.", "val": ValidationStatus.VALID},
    {"idx": 8, "severity": SeverityLevel.HIGH, "score": 7.6, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.MEDICAL, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Gulberg III, Lahore", "vol": "Hina Cantt", "urdu": "Sugar ki insulin khatam hai, mareez ki halat bigar rahi hai.", "en": "Insulin exhausted for diabetic patient, condition deteriorating.", "val": ValidationStatus.VALID},
    {"idx": 9, "severity": SeverityLevel.HIGH, "score": 7.4, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.EDUCATION, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "I-8/4, Islamabad", "vol": "Sana I-8", "urdu": "Fee na denay par bachon ko school se nikalne ki warning mili hai.", "en": "Children facing school expulsion due to unpaid tuition fees.", "val": ValidationStatus.VALID},
    {"idx": 10, "severity": SeverityLevel.HIGH, "score": 7.2, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Clifton, Karachi", "vol": "Asad Clifton", "urdu": "Bijli ka meter kat gaya hai, bimar walida garmi se behal hain.", "en": "Electricity disconnected, bedridden mother suffering in heatwave.", "val": ValidationStatus.VALID},
    {"idx": 11, "severity": SeverityLevel.HIGH, "score": 7.0, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Faisal Town, Lahore", "vol": "Rizwan Faisal Town", "urdu": "Dihaari nahi lagi 3 din se, ghar mein chulha nahi jala.", "en": "Daily wager without work for 3 days, family without food.", "val": ValidationStatus.VALID},
    {"idx": 12, "severity": SeverityLevel.HIGH, "score": 6.8, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.MEDICAL, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "Blue Area, Islamabad", "vol": "Zubair Blue Area", "urdu": "Heart patient ki monthly medicine leni hai, paise nahi.", "en": "Monthly cardiac medicine required, unable to afford.", "val": ValidationStatus.VALID},
    {"idx": 13, "severity": SeverityLevel.HIGH, "score": 6.7, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.FLOOD_RELIEF, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Malir, Karachi", "vol": "Hamza Malir", "urdu": "Barsaat ke paani se kacha kamra gir gaya, tarpaulin ki zaroorat hai.", "en": "Rain collapsed mud room, waterproof tarpaulin required immediately.", "val": ValidationStatus.VALID},
    {"idx": 14, "severity": SeverityLevel.HIGH, "score": 6.5, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "G-9 Karachi Company, Islamabad", "vol": "Huma G-9", "urdu": "6 afrad ka khandan hai, rashan pack darkar hai.", "en": "Family of 6 requires dry ration food parcel.", "val": ValidationStatus.VALID},
    {"idx": 15, "severity": SeverityLevel.HIGH, "score": 6.3, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Shadman, Lahore", "vol": "Saad Shadman", "urdu": "Makaan ka kiraya 2 mah se baqi hai, bedakhli ka khatra hai.", "en": "Two months rent pending, facing eviction threat.", "val": ValidationStatus.VALID},
    {"idx": 16, "severity": SeverityLevel.HIGH, "score": 6.0, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.EDUCATION, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Allama Iqbal Town, Lahore", "vol": "Maryam Iqbal Town", "urdu": "Matric ke exam fees jama karani hai aakhri tareekh hai.", "en": "Matriculation board exam fees deadline approaching.", "val": ValidationStatus.VALID},

    # ── 14 MEDIUM cases (~35%) ──
    {"idx": 17, "severity": SeverityLevel.MEDIUM, "score": 5.8, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Federal B Area, Karachi", "vol": "Suleman FB Area", "urdu": "Mahinay ke aakhir mein rashan tang ho gaya hai.", "en": "Ration shortage near end of month for family of 4.", "val": ValidationStatus.VALID},
    {"idx": 18, "severity": SeverityLevel.MEDIUM, "score": 5.6, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EDUCATION, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "F-10 Markaz, Islamabad", "vol": "Taimoor F-10", "urdu": "Bachon ki kitabein aur uniform chahiye nayi class ke liye.", "en": "School books and uniform required for new academic session.", "val": ValidationStatus.VALID},
    {"idx": 19, "severity": SeverityLevel.MEDIUM, "score": 5.4, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.MEDICAL, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "DHA Phase 5, Karachi", "vol": "Farhan DHA", "urdu": "Eye checkup aur spectacles ki zaroorat hai buzurg ko.", "en": "Eye checkup and prescription spectacles required for elderly person.", "val": ValidationStatus.VALID},
    {"idx": 20, "severity": SeverityLevel.MEDIUM, "score": 5.2, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "DHA Phase 3, Lahore", "vol": "Kashif DHA", "urdu": "Sui gas ka bill bohot zyada agya hai, installment chahiye.", "en": "High utility gas bill assistance requested.", "val": ValidationStatus.VALID},
    {"idx": 21, "severity": SeverityLevel.MEDIUM, "score": 5.0, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "E-11, Islamabad", "vol": "Adnan E-11", "urdu": "Monthly rashan packet ki darkhwast hai.", "en": "Request for monthly welfare ration pack.", "val": ValidationStatus.VALID},
    {"idx": 22, "severity": SeverityLevel.MEDIUM, "score": 4.8, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EDUCATION, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Lahore Cantt, Lahore", "vol": "Hina Cantt", "urdu": "College ki registeration fee ke liye madad.", "en": "Assistance for college registration fee.", "val": ValidationStatus.VALID},
    {"idx": 23, "severity": SeverityLevel.MEDIUM, "score": 4.7, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.MEDICAL, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Saddar, Karachi", "vol": "Nida Saddar", "urdu": "Physiotherapy sessions ke charges afford nahi hotay.", "en": "Unable to afford physiotherapy charges for rehabilitation.", "val": ValidationStatus.VALID},
    {"idx": 24, "severity": SeverityLevel.MEDIUM, "score": 4.5, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Islamabad", "loc": "Bahria Town Phase 4, Islamabad", "vol": "Omer Bahria", "urdu": "Khandan mein 7 afrad hain, aate ki bori chahiye.", "en": "Family of 7 needs a bag of wheat flour.", "val": ValidationStatus.VALID},
    {"idx": 25, "severity": SeverityLevel.MEDIUM, "score": 4.3, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.DISPATCHED, "city": "Lahore", "loc": "Model Town, Lahore", "vol": "Bilal Lahore", "urdu": "Rikshaw ki marammat karani hai rozgar ke liye.", "en": "Auto-rickshaw repair funds needed to resume livelihoods.", "val": ValidationStatus.VALID},
    {"idx": 26, "severity": SeverityLevel.MEDIUM, "score": 4.2, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.DISPATCHED, "city": "Karachi", "loc": "Gulshan-e-Iqbal, Karachi", "vol": "Tariq Karachi", "urdu": "Bhook aur tangdasti se pareshan hain.", "en": "Facing poverty and food shortage.", "val": ValidationStatus.VALID},
    # In-progress / review cases
    {"idx": 27, "severity": SeverityLevel.MEDIUM, "score": 5.5, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.FOOD, "status": DispatchStatus.PENDING, "city": "Karachi", "loc": "Clifton, Karachi", "vol": None, "urdu": "Naya case darj hua hai, verification baqi hai.", "en": "Newly received food assistance application.", "val": None},
    {"idx": 28, "severity": SeverityLevel.MEDIUM, "score": 5.0, "ts": TimeSensitivity.TODAY, "crisis": CrisisType.MEDICAL, "status": DispatchStatus.PENDING, "city": "Lahore", "loc": "Gulberg, Lahore", "vol": None, "urdu": "Dawai ke liye darkhwast jama hui hai.", "en": "New medical application waiting for intake.", "val": None},
    {"idx": 29, "severity": SeverityLevel.MEDIUM, "score": 4.8, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EDUCATION, "status": DispatchStatus.PROCESSING, "city": "Islamabad", "loc": "F-8, Islamabad", "vol": None, "urdu": "Bachay ki school fee ki tasdeeq chal rahi hai.", "en": "School fee assistance being evaluated by agents.", "val": None},
    {"idx": 30, "severity": SeverityLevel.MEDIUM, "score": 4.5, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.PROCESSING, "city": "Karachi", "loc": "Korangi, Karachi", "vol": None, "urdu": "Intake mukammal, volunteer match ho raha hai.", "en": "Intake completed, volunteer matching in progress.", "val": ValidationStatus.VALID},

    # ── 10 LOW cases (~25%) ──
    {"idx": 31, "severity": SeverityLevel.LOW, "score": 3.8, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EDUCATION, "status": DispatchStatus.PENDING_MANUAL, "city": "Lahore", "loc": "Johar Town, Lahore", "vol": None, "urdu": "School bag aur stationery chahiye aglay mahinay ke liye.", "en": "Stationery and school bag requested for next month.", "val": ValidationStatus.NEED_MORE_INFO},
    {"idx": 32, "severity": SeverityLevel.LOW, "score": 3.5, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.PENDING_MANUAL, "city": "Islamabad", "loc": "G-11, Islamabad", "vol": None, "urdu": "Information na mukammal hai, dobara rabta darkar hai.", "en": "Information incomplete, human review requested.", "val": ValidationStatus.NEED_MORE_INFO},
    {"idx": 33, "severity": SeverityLevel.LOW, "score": 3.2, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.PENDING_MANUAL, "city": "Karachi", "loc": "Nazimabad, Karachi", "vol": None, "urdu": "Small business loan inquiry.", "en": "Small business assistance inquiry.", "val": ValidationStatus.NEED_MORE_INFO},
    {"idx": 34, "severity": SeverityLevel.LOW, "score": 3.0, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EDUCATION, "status": DispatchStatus.PENDING_MANUAL, "city": "Lahore", "loc": "Model Town, Lahore", "vol": None, "urdu": "Online course certificate fees ki darkhwast.", "en": "Online course certification fee sponsorship.", "val": ValidationStatus.NEED_MORE_INFO},
    {"idx": 35, "severity": SeverityLevel.LOW, "score": 2.8, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.PENDING, "city": "Islamabad", "loc": "F-10, Islamabad", "vol": None, "urdu": "Ration pack query.", "en": "General query regarding ration distribution.", "val": None},
    {"idx": 36, "severity": SeverityLevel.LOW, "score": 2.5, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.PROCESSING, "city": "Karachi", "loc": "Saddar, Karachi", "vol": None, "urdu": "General welfare support inquiry.", "en": "General welfare support inquiry.", "val": None},
    {"idx": 37, "severity": SeverityLevel.LOW, "score": 2.0, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.PENDING, "city": "Lahore", "loc": "Cantt, Lahore", "vol": None, "urdu": "Seasonal ration request.", "en": "Seasonal ration distribution request.", "val": None},
    # 1 FAILED case
    {"idx": 38, "severity": SeverityLevel.LOW, "score": 1.0, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.FAILED, "city": "Karachi", "loc": "Unknown", "vol": None, "urdu": "test 123 broken input ???", "en": "Corrupted or gibberish input that failed processing.", "val": ValidationStatus.INVALID},
    # 2 INVALID cases
    {"idx": 39, "severity": SeverityLevel.LOW, "score": 0.0, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.FOOD, "status": DispatchStatus.FAILED, "city": "Lahore", "loc": "Lahore", "vol": None, "urdu": "Duplicate fake applicant claiming false identity.", "en": "Detected fraud / duplicate identity pattern.", "val": ValidationStatus.INVALID},
    {"idx": 40, "severity": SeverityLevel.LOW, "score": 0.0, "ts": TimeSensitivity.THIS_WEEK, "crisis": CrisisType.EMERGENCY_CASH, "status": DispatchStatus.FAILED, "city": "Islamabad", "loc": "Islamabad", "vol": None, "urdu": "Spam commercial marketing request.", "en": "Non-humanitarian marketing spam.", "val": ValidationStatus.INVALID},
]


# ── SEED EXECUTION ───────────────────────────────────────────

async def run_seed(
    ngo_email: str = "admin@saylani.org",
    reset: bool = False,
    auto_yes: bool = False,
    mirror_sheets: bool = False,
) -> None:
    print("\n" + "=" * 70)
    print("  RaahAI Mock Data Seeding (Hackathon Demo)")
    print("=" * 70)

    # 1. Initialize Firebase
    initialize_firebase()
    db = get_db()

    project_id = os.getenv("FIREBASE_PROJECT_ID") or getattr(settings, "FIREBASE_PROJECT_ID", "unknown-project")
    print(f"\n[Firebase] Target Project ID : {project_id}")
    print(f"[Firebase] Target NGO Email  : {ngo_email}")
    print(f"[Firebase] Reset Seed Data   : {'YES (is_seed docs will be wiped)' if reset else 'NO (idempotent upsert)'}")
    print(f"[Firebase] Mirror to Sheets  : {'YES' if mirror_sheets else 'NO'}")

    # Confirmation prompt unless --yes is specified
    if not auto_yes:
        confirm = input("\nProceed with seeding? (y/N): ").strip().lower()
        if confirm != "y":
            print("Aborted by user.")
            return

    # 2. Find or Create NGO (never duplicate!)
    print("\n[1/4] Resolving NGO...")
    existing_ngo = await get_ngo_by_email(ngo_email)
    if existing_ngo:
        ngo_id = existing_ngo["ngo_id"]
        print(f"  ✓ Found existing NGO: '{existing_ngo.get('name')}' (ngo_id={ngo_id})")
    else:
        ngo_id = "ngo-saylani-seed-01"
        ngo_data = {
            "ngo_id": ngo_id,
            "name": "Saylani Welfare International Trust (Demo)",
            "email": ngo_email.lower(),
            "password_hash": hash_password("password123"),
            "crisis_types": ["food", "medical", "education", "emergency_cash", "flood_relief"],
            "locations": ["Karachi", "Lahore", "Islamabad"],
            "created_at": datetime.now(timezone.utc).isoformat(),
            "is_seed": True,
        }
        await write_ngo(ngo_id, ngo_data)
        print(f"  ✓ Created seed NGO: '{ngo_data['name']}' (ngo_id={ngo_id})")

    # 3. Handle --reset (delete only is_seed=True docs)
    if reset:
        print("\n[Reset] Purging existing is_seed=True documents...")
        for col_name in [settings.COLLECTION_VOLUNTEERS, settings.COLLECTION_CASES, "dispatch_logs"]:
            col_ref = db.collection(col_name)
            docs = col_ref.where("is_seed", "==", True).stream()
            deleted_count = 0
            for doc in docs:
                doc.reference.delete()
                deleted_count += 1
            print(f"  - Deleted {deleted_count} seed docs from '{col_name}'")

    # 4. Seed Volunteers (~30: 10 Karachi, 10 Lahore, 10 Islamabad)
    print("\n[2/4] Seeding Volunteers (30 total: 10 Karachi, 10 Lahore, 10 Islamabad)...")
    vol_col = db.collection(settings.COLLECTION_VOLUNTEERS)
    for v in VOLUNTEER_CATALOG:
        doc_data = {
            "volunteer_id": v["id"],
            "name": v["name"],
            "location": v["location"],
            "area": v["location"],  # Support both location and area for matching
            "skills": v["skills"],
            "is_available": v["is_available"],
            "assigned_ngo_id": ngo_id,
            "rating": round(random.uniform(4.5, 5.0), 1),
            "phone": f"0300{random.randint(1000000, 1999999)}",
            "is_seed": True,
            "seeded_at": datetime.now(timezone.utc).isoformat(),
        }
        vol_col.document(v["id"]).set(doc_data, merge=True)
    print(f"  ✓ 30 Volunteers upserted with deterministic IDs.")

    # 5. Seed Cases (~40 cases with realistic severity, traces, and timestamps)
    print("\n[3/4] Seeding Cases (40 total across 14-day timeline)...")
    cases_col = db.collection(settings.COLLECTION_CASES)
    dispatch_logs_col = db.collection("dispatch_logs")
    now = datetime.now(timezone.utc)

    seeded_cases = []
    for c_def in CASE_DEFINITIONS:
        cid = f"seed_case_{c_def['idx']:02d}"
        days_ago = (40 - c_def["idx"]) % 14  # distributed over past 14 days
        hours_ago = (c_def["idx"] * 3) % 24
        case_created_dt = now - timedelta(days=days_ago, hours=hours_ago)
        created_iso = case_created_dt.isoformat()

        fake_phone = f"0300{c_def['idx']:07d}"  # Obviously fake: 03000000001, etc.
        applicant_name = NAMES[(c_def["idx"] - 1) % len(NAMES)]
        ticket_id = f"TKT-SEED-{c_def['idx']:03d}" if c_def["status"] == DispatchStatus.DISPATCHED else None

        # Build 5-stage trace
        trace = [
            TraceObject(
                agent="IntakeAgent",
                timestamp=created_iso,
                action="RAW_INPUT_PARSED",
                reasoning=f"Extracted applicant details from submission in {c_def['city']}.",
                tool_calls=["gemini_api:extract"],
                output_summary=f"Parsed applicant '{applicant_name}', crisis '{c_def['crisis'].value}'.",
            ),
            TraceObject(
                agent="ValidationAgent",
                timestamp=(case_created_dt + timedelta(seconds=2)).isoformat(),
                action="VALIDATED" if c_def["val"] == ValidationStatus.VALID else "FLAGGED",
                reasoning="Authenticated identity and verified crisis signals." if c_def["val"] == ValidationStatus.VALID else "Flagged for manual review.",
                tool_calls=[],
                output_summary=f"Validation: {c_def['val'].value if c_def['val'] else 'PENDING'}.",
            ),
            TraceObject(
                agent="SeverityImpactAgent",
                timestamp=(case_created_dt + timedelta(seconds=4)).isoformat(),
                action=f"Score: {c_def['score']}/10",
                reasoning=f"Computed urgency score {c_def['score']} based on poverty and vulnerability factors.",
                tool_calls=["gemini_api:severity"],
                output_summary=f"Severity: {c_def['severity'].value}. Time Sensitivity: {c_def['ts'].value}.",
            ),
            TraceObject(
                agent="ActionAgent",
                timestamp=(case_created_dt + timedelta(seconds=6)).isoformat(),
                action="ACTION_PLAN_GENERATED",
                reasoning=f"Created relief plan and allocated supplies for {c_def['crisis'].value}.",
                tool_calls=[],
                output_summary=f"Action: Dispatch relief pack in {c_def['city']}.",
            ),
            TraceObject(
                agent="DispatchAgent",
                timestamp=(case_created_dt + timedelta(seconds=8)).isoformat(),
                action=f"STATUS_{c_def['status'].value}",
                reasoning=f"Assigned to volunteer '{c_def['vol']}'. Generated ticket {ticket_id}." if c_def["vol"] else "Queued for review.",
                tool_calls=["firebase_firestore:case_update"] + (["sheets_mcp:update_row"] if mirror_sheets else []),
                output_summary=f"Status: {c_def['status'].value}. Volunteer: {c_def['vol'] or 'None'}.",
            ),
        ]

        scoring_breakdown = {
            "base_score": round(c_def["score"] * 0.6, 1),
            "vulnerability_addition": round(c_def["score"] * 0.4, 1),
            "final_score": c_def["score"],
        }

        case_obj = CaseObject(
            case_id=cid,
            applicant_name=applicant_name,
            phone=fake_phone,
            location_normalized=c_def["loc"],
            crisis_type=c_def["crisis"].value,
            family_size=random.randint(3, 8),
            income_monthly=0 if c_def["score"] > 8.0 else random.choice([5000, 10000, 15000]),
            description_original=c_def["urdu"],
            description_en=c_def["en"],
            validation_status=c_def["val"],
            severity_score=c_def["score"],
            severity_level=c_def["severity"],
            time_sensitivity=c_def["ts"],
            volunteer_assigned=c_def["vol"],
            ticket_id=ticket_id,
            dispatch_status=c_def["status"],
            pipeline_stage="completed" if c_def["status"] == DispatchStatus.DISPATCHED else "dispatch_agent",
            assigned_ngo_id=ngo_id,
            scoring_breakdown=scoring_breakdown,
            agent_trace=trace,
            submission_source="flutter_app",
        )

        doc_dict = case_obj.to_firestore_dict()
        doc_dict["is_seed"] = True
        doc_dict["created_at"] = created_iso

        cases_col.document(cid).set(doc_dict, merge=True)
        seeded_cases.append((cid, c_def))

        # Write dispatch log for dispatched cases
        if ticket_id and c_def["vol"]:
            dispatch_log_data = {
                "ticket_id": ticket_id,
                "case_id": cid,
                "volunteer_name": c_def["vol"],
                "dispatched_at": (case_created_dt + timedelta(seconds=8)).isoformat(),
                "severity_score": c_def["score"],
                "severity_level": c_def["severity"].value,
                "crisis_type": c_def["crisis"].value,
                "sms_draft": f"Assalam o Alaikum! Aapki application accept ho gayi. Volunteer {c_def['vol']} rabta karein gay. Ticket: {ticket_id}.",
                "action_summary": f"Relief dispatched to {c_def['loc']}.",
                "is_seed": True,
            }
            dispatch_logs_col.document(ticket_id).set(dispatch_log_data, merge=True)

    print(f"  ✓ 40 Cases upserted with deterministic IDs (seed_case_01 - seed_case_40).")

    # 6. Optional: Mirror cases into Google Sheets
    if mirror_sheets:
        print("\n[4/4] Mirroring Cases to Google Sheets...")
        from backend.services import sheets_service
        count = 0
        for cid, c_def in seeded_cases[:10]:  # Mirror top 10 to avoid hitting API quota
            try:
                sheet_tab = "high_priority" if c_def["severity"] in (SeverityLevel.CRITICAL, SeverityLevel.HIGH) else "low_priority"
                if c_def["status"] == DispatchStatus.FAILED or c_def["val"] == ValidationStatus.INVALID:
                    sheet_tab = "rejected"
                elif c_def["status"] == DispatchStatus.PENDING_MANUAL:
                    sheet_tab = "needs_review"

                await sheets_service.update_or_append_case(
                    target_sheet=sheet_tab,
                    case_id=cid,
                    applicant_name=f"Demo Applicant ({cid})",
                    phone=f"0300{c_def['idx']:07d}",
                    location=c_def["loc"],
                    crisis_type=c_def["crisis"].value,
                    family_size=4,
                    income_monthly=0,
                    description_original=c_def["urdu"],
                    description_en=c_def["en"],
                    validation_status=c_def["val"].value if c_def["val"] else None,
                    validation_reasons=[],
                    fraud_signals=[],
                    severity_score=c_def["score"],
                    severity_level=c_def["severity"].value,
                    time_sensitivity=c_def["ts"].value,
                    key_insight=f"Seeded case {cid}",
                    delay_consequence="Poverty impact",
                    action_plan="Emergency relief",
                    resource_request="Basic pack",
                    ticket_id=f"TKT-SEED-{c_def['idx']:03d}",
                    assigned_ngo_id=ngo_id,
                )
                count += 1
            except Exception as e:
                print(f"    Warning: Sheets mirror skipped for {cid}: {e}")
        print(f"  ✓ Mirrored {count} cases to Google Sheets.")
    else:
        print("\n[4/4] Google Sheets mirror skipped (use --sheets to enable).")

    print("\n" + "=" * 70)
    print("  SEEDING COMPLETED SUCCESSFULLY")
    print(f"  NGO ID     : {ngo_id}")
    print(f"  NGO Login  : {ngo_email} / password123")
    print("  Volunteers : 30 seeded (is_seed=True)")
    print("  Cases      : 40 seeded (is_seed=True)")
    print("=" * 70 + "\n")


def main():
    parser = argparse.ArgumentParser(description="RaahAI Mock Data Seeding Tool")
    parser.add_argument("--ngo-email", default="admin@saylani.org", help="Target NGO email")
    parser.add_argument("--reset", action="store_true", help="Delete existing seed documents before inserting")
    parser.add_argument("--yes", "-y", action="store_true", help="Skip confirmation prompt")
    parser.add_argument("--sheets", action="store_true", help="Mirror cases into Google Sheets")
    args = parser.parse_args()

    asyncio.run(
        run_seed(
            ngo_email=args.ngo_email,
            reset=args.reset,
            auto_yes=args.yes,
            mirror_sheets=args.sheets,
        )
    )


if __name__ == "__main__":
    main()
