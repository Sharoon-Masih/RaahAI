# backend/services/firebase_service.py
# ============================================================
# Firebase Admin SDK — ONLY interface between FastAPI and Firestore.
# NO agent accesses Firestore directly. ALL writes go through here.
# ============================================================

from __future__ import annotations

import asyncio
import logging
import os
from pathlib import Path
from typing import Any, Optional

import firebase_admin
from firebase_admin import credentials, firestore
from google.cloud.firestore_v1 import DocumentReference
from google.cloud.firestore_v1.base_query import FieldFilter

from backend.config import settings

logger = logging.getLogger(__name__)

# ── Singleton guard ─────────────────────────────────────────

_app: Optional[firebase_admin.App] = None
_db: Optional[Any] = None  # firestore.Client


def _resolve_service_account() -> Optional[str]:
    """Find the Firebase service account JSON file."""
    candidates = [
        settings.FIREBASE_SERVICE_ACCOUNT_PATH,
        Path(__file__).parent.parent.parent / "firebase_cred.json",
        Path(__file__).parent.parent / "firebase_cred.json",
        Path(__file__).parent.parent.parent / "firebase-adminsdk.json",
        Path(__file__).parent.parent / "firebase-adminsdk.json",
        Path(__file__).parent.parent.parent / ".secrets" / "firebase-adminsdk.json",
    ]
    for p in candidates:
        if not p:
            continue
        path = Path(p)
        if path.exists():
            return str(path)
    return None


def initialize_firebase() -> None:
    """
    Initialize Firebase Admin SDK once (idempotent).
    Called at FastAPI startup.
    """
    global _app, _db

    if _app is not None:
        return  # Already initialized

    sa_path = _resolve_service_account()

    try:
        if sa_path:
            cred = credentials.Certificate(sa_path)
            _app = firebase_admin.initialize_app(cred)
            logger.info(f"Firebase initialized with service account: {sa_path}")
        elif settings.FIREBASE_PROJECT_ID:
            # Use Application Default Credentials (GCP Cloud Run / local gcloud auth)
            cred = credentials.ApplicationDefault()
            _app = firebase_admin.initialize_app(
                cred, {"projectId": settings.FIREBASE_PROJECT_ID}
            )
            logger.info(
                f"Firebase initialized with ADC, project: {settings.FIREBASE_PROJECT_ID}"
            )
        else:
            raise RuntimeError(
                "Firebase not configured. Set FIREBASE_SERVICE_ACCOUNT_PATH or "
                "FIREBASE_PROJECT_ID in your .env file."
            )

        _db = firestore.client()
        logger.info("Firestore client ready.")

    except Exception as exc:
        logger.error(f"Firebase initialization failed: {exc}")
        raise


def get_db() -> Any:
    """Return initialized Firestore client. Raises if not initialized."""
    if _db is None:
        raise RuntimeError(
            "Firestore client is not initialized. Call initialize_firebase() first."
        )
    return _db


# ── Collection helpers ──────────────────────────────────────

def _col(name: str):
    return get_db().collection(name)


# ── cases/ ──────────────────────────────────────────────────

def _write_case_sync(case_dict: dict) -> str:
    case_id: str = case_dict["case_id"]
    _col(settings.COLLECTION_CASES).document(case_id).set(case_dict)
    logger.info(f"[Firebase] cases/{case_id} written.")
    return case_id


async def write_case(case_dict: dict) -> str:
    """
    Write a CaseObject dict to cases/{case_id}.
    Returns the case_id on success.
    Raises on Firestore error.
    """
    return await asyncio.to_thread(_write_case_sync, case_dict)


def _upsert_case_sync(case_dict: dict) -> str:
    case_id: str = case_dict["case_id"]
    _col(settings.COLLECTION_CASES).document(case_id).set(case_dict, merge=True)
    logger.info(f"[Firebase] cases/{case_id} upserted (merge=True).")
    return case_id


async def upsert_case(case_dict: dict) -> str:
    """
    Upsert a CaseObject dict to cases/{case_id} using set(merge=True).
    Safe to call at any pipeline stage whether document exists or not.
    """
    return await asyncio.to_thread(_upsert_case_sync, case_dict)


def _get_case_sync(case_id: str) -> Optional[dict]:
    doc = _col(settings.COLLECTION_CASES).document(case_id).get()
    return doc.to_dict() if doc.exists else None


async def get_case(case_id: str) -> Optional[dict]:
    """Retrieve a case document. Returns None if not found."""
    return await asyncio.to_thread(_get_case_sync, case_id)


def _find_case_by_dedup_hash_sync(dedup_hash: str) -> Optional[dict]:
    try:
        docs = (
            _col(settings.COLLECTION_CASES)
            .where(filter=FieldFilter("dedup_hash", "==", dedup_hash))
            .limit(1)
            .stream()
        )
        for d in docs:
            return d.to_dict()
    except Exception as exc:
        logger.warning(f"[Firebase] Error finding case by dedup_hash: {exc}")
    return None


async def find_case_by_dedup_hash(dedup_hash: str) -> Optional[dict]:
    """Find recent case matching dedup_hash."""
    return await asyncio.to_thread(_find_case_by_dedup_hash_sync, dedup_hash)


def _update_case_fields_sync(case_id: str, fields: dict) -> None:
    _col(settings.COLLECTION_CASES).document(case_id).set(fields, merge=True)
    logger.info(f"[Firebase] cases/{case_id} updated: {list(fields.keys())}")


async def update_case_fields(case_id: str, fields: dict) -> None:
    """Partial update of a case document (safe upsert with merge=True)."""
    await asyncio.to_thread(_update_case_fields_sync, case_id, fields)


def _list_cases_sync(limit: int, status_filter: Optional[str]) -> list[dict]:
    col = _col(settings.COLLECTION_CASES)
    query = col.order_by("pipeline_stage")
    if status_filter:
        query = col.where(filter=FieldFilter("dispatch_status", "==", status_filter))
    docs = query.limit(limit).stream()
    return [d.to_dict() for d in docs]


async def list_cases(limit: int = 100, status_filter: Optional[str] = None) -> list[dict]:
    """List cases with optional dispatch_status filter."""
    return await asyncio.to_thread(_list_cases_sync, limit, status_filter)


def _list_cases_for_ngo_sync(ngo_id: Optional[str]) -> list[dict]:
    col = _col(settings.COLLECTION_CASES)
    if ngo_id:
        query = col.where(filter=FieldFilter("assigned_ngo_id", "==", ngo_id))
    else:
        query = col
    docs = query.stream()
    return [d.to_dict() for d in docs]


async def list_cases_for_ngo(ngo_id: Optional[str] = None) -> list[dict]:
    """Fetch all cases assigned to a specific NGO for dashboard/application filtering.
    If ngo_id is None, returns all cases."""
    return await asyncio.to_thread(_list_cases_for_ngo_sync, ngo_id)


# ── traces/ ─────────────────────────────────────────────────

def _write_trace_sync(case_id: str, trace_dict: dict) -> None:
    agent = trace_dict.get("agent", "unknown")
    doc_id = f"{case_id}__{agent}"
    _col(settings.COLLECTION_TRACES).document(doc_id).set(
        {"case_id": case_id, **trace_dict}
    )
    logger.info(f"[Firebase] traces/{doc_id} written.")


async def write_trace(case_id: str, trace_dict: dict) -> None:
    """
    Write an individual TraceObject to traces/{case_id}/entries/{agent}.
    The traces collection mirrors the agent_trace array for independent querying.
    """
    await asyncio.to_thread(_write_trace_sync, case_id, trace_dict)


# ── dispatch_logs/ ──────────────────────────────────────────

def _write_dispatch_log_sync(ticket_id: str, log_dict: dict) -> None:
    _col(settings.COLLECTION_DISPATCH_LOGS).document(ticket_id).set(log_dict)
    logger.info(f"[Firebase] dispatch_logs/{ticket_id} written.")


async def write_dispatch_log(ticket_id: str, log_dict: dict) -> None:
    """Write a dispatch log to dispatch_logs/{ticket_id}."""
    await asyncio.to_thread(_write_dispatch_log_sync, ticket_id, log_dict)


def _get_dispatch_log_sync(ticket_id: str) -> Optional[dict]:
    doc = _col(settings.COLLECTION_DISPATCH_LOGS).document(ticket_id).get()
    return doc.to_dict() if doc.exists else None


async def get_dispatch_log(ticket_id: str) -> Optional[dict]:
    """Retrieve a dispatch log by ticket ID."""
    return await asyncio.to_thread(_get_dispatch_log_sync, ticket_id)


# ── volunteers/ ─────────────────────────────────────────────

def _get_available_volunteers_sync() -> list[dict]:
    docs = (
        _col(settings.COLLECTION_VOLUNTEERS)
        .where(filter=FieldFilter("is_available", "==", True))
        .stream()
    )
    return [d.to_dict() for d in docs]


def _get_all_volunteers_sync() -> list[dict]:
    docs = _col(settings.COLLECTION_VOLUNTEERS).stream()
    return [d.to_dict() for d in docs]


async def get_available_volunteers() -> list[dict]:
    """Query all volunteers where is_available == True."""
    return await asyncio.to_thread(_get_available_volunteers_sync)


async def get_all_volunteers() -> list[dict]:
    """Query all volunteers regardless of availability status."""
    return await asyncio.to_thread(_get_all_volunteers_sync)


# ── stats ────────────────────────────────────────────────────

def _get_case_stats_sync() -> dict:
    col = _col(settings.COLLECTION_CASES)
    all_docs = list(col.stream())
    total = len(all_docs)

    counts = {
        "PENDING": 0,
        "PROCESSING": 0,
        "DISPATCHED": 0,
        "FAILED": 0,
        "PENDING_MANUAL": 0,
    }
    critical = 0

    for doc in all_docs:
        data = doc.to_dict()
        status = data.get("dispatch_status", "PENDING")
        if status in counts:
            counts[status] += 1
        if data.get("severity_level") == "CRITICAL":
            critical += 1

    return {
        "total": total,
        "pending": counts["PENDING"],
        "processing": counts["PROCESSING"],
        "dispatched": counts["DISPATCHED"],
        "failed": counts["FAILED"],
        "pending_manual": counts["PENDING_MANUAL"],
        "critical": critical,
    }


async def get_case_stats() -> dict:
    """Aggregate counts by dispatch_status for the dashboard."""
    return await asyncio.to_thread(_get_case_stats_sync)


# ── ngos/ (Custom Auth & CRUD) ───────────────────────────────

import hashlib
import os

def hash_password(password: str) -> str:
    """Hash password securely using built-in hashlib PBKDF2."""
    salt = os.urandom(16)
    db_hash = hashlib.pbkdf2_hmac('sha256', password.encode('utf-8'), salt, 100000)
    return f"{salt.hex()}:{db_hash.hex()}"


def verify_password(password: str, hashed_password: str) -> bool:
    """Verify password against hashed password."""
    try:
        salt_hex, hash_hex = hashed_password.split(':')
        salt = bytes.fromhex(salt_hex)
        db_hash = bytes.fromhex(hash_hex)
        new_hash = hashlib.pbkdf2_hmac('sha256', password.encode('utf-8'), salt, 100000)
        return new_hash == db_hash
    except Exception:
        return False


def _write_ngo_sync(ngo_id: str, ngo_data: dict) -> None:
    _col(settings.COLLECTION_NGOS).document(ngo_id).set(ngo_data)
    logger.info(f"[Firebase] ngos/{ngo_id} written.")


async def write_ngo(ngo_id: str, ngo_data: dict) -> None:
    """Write or update an NGO profile in firestore."""
    await asyncio.to_thread(_write_ngo_sync, ngo_id, ngo_data)


def _get_ngo_by_email_sync(email: str) -> Optional[dict]:
    docs = (
        _col(settings.COLLECTION_NGOS)
        .where(filter=FieldFilter("email", "==", email.lower()))
        .limit(1)
        .stream()
    )
    for d in docs:
        return d.to_dict()
    return None


async def get_ngo_by_email(email: str) -> Optional[dict]:
    """Retrieve an NGO profile from Firestore by email (case-insensitive)."""
    return await asyncio.to_thread(_get_ngo_by_email_sync, email)


def _get_ngo_by_id_sync(ngo_id: str) -> Optional[dict]:
    doc = _col(settings.COLLECTION_NGOS).document(ngo_id).get()
    return doc.to_dict() if doc.exists else None


async def get_ngo_by_id(ngo_id: str) -> Optional[dict]:
    """Retrieve an NGO profile from Firestore by ID."""
    return await asyncio.to_thread(_get_ngo_by_id_sync, ngo_id)

