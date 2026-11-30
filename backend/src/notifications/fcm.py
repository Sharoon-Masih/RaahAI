# backend/src/notifications/fcm.py
# ============================================================
# Firebase Cloud Messaging (FCM) sender ONLY.
# Firestore is NOT used anywhere in this codebase.
# Supports PUSH_MODE=mock (local dev/tests) and PUSH_MODE=live.
# ============================================================

from __future__ import annotations

import asyncio
import logging
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

from backend.src.common.config import settings

logger = logging.getLogger(__name__)

_fcm_app = None
_fcm_init_attempted = False


@dataclass
class FCMResult:
    ok: bool
    status: str  # SENT | FAILED | MOCK | NO_DEVICE
    message_id: Optional[str] = None
    error: Optional[str] = None
    invalid_tokens: list[str] | None = None


def _init_fcm_if_needed() -> bool:
    global _fcm_app, _fcm_init_attempted
    if _fcm_app is not None:
        return True
    if _fcm_init_attempted:
        return False
    _fcm_init_attempted = True

    cred_path = settings.FCM_CREDENTIALS_PATH
    if not cred_path or not Path(cred_path).exists():
        logger.warning("[FCM] FCM_CREDENTIALS_PATH missing or file not found; live push disabled.")
        return False

    try:
        import firebase_admin
        from firebase_admin import credentials

        try:
            _fcm_app = firebase_admin.get_app("raahai_fcm")
        except ValueError:
            cred = credentials.Certificate(cred_path)
            _fcm_app = firebase_admin.initialize_app(cred, name="raahai_fcm")
        logger.info("[FCM] Firebase Cloud Messaging initialized.")
        return True
    except Exception as exc:
        logger.error(f"[FCM] Initialization failed: {exc}")
        return False


def _send_multicast_sync(
    tokens: list[str],
    title: str,
    body: str,
    data: dict[str, str],
) -> FCMResult:
    from firebase_admin import messaging

    if not _init_fcm_if_needed():
        return FCMResult(
            ok=False,
            status="FAILED",
            error="FCM credentials not configured.",
        )

    msg = messaging.MulticastMessage(
        notification=messaging.Notification(title=title, body=body),
        data={str(k): str(v) for k, v in data.items()},
        tokens=tokens,
    )
    batch_resp = messaging.send_each_for_multicast(msg, app=_fcm_app)

    invalid_tokens: list[str] = []
    first_msg_id: Optional[str] = None
    errors: list[str] = []

    for idx, resp in enumerate(batch_resp.responses):
        if resp.success:
            if first_msg_id is None:
                first_msg_id = resp.message_id
        else:
            err_str = str(resp.exception) if resp.exception else "Unknown FCM error"
            errors.append(err_str)
            if "UNREGISTERED" in err_str.upper() or "NOT_FOUND" in err_str.upper() or "INVALID" in err_str.upper():
                invalid_tokens.append(tokens[idx])

    if batch_resp.success_count > 0:
        return FCMResult(
            ok=True,
            status="SENT",
            message_id=first_msg_id,
            invalid_tokens=invalid_tokens,
        )

    return FCMResult(
        ok=False,
        status="FAILED",
        error="; ".join(errors)[:500] if errors else "FCM delivery failed.",
        invalid_tokens=invalid_tokens,
    )


async def send_push_to_tokens(
    tokens: list[str],
    title: str,
    body: str,
    data: dict[str, str],
) -> FCMResult:
    """Send push notification to a list of FCM device tokens (or mock in dev/test)."""
    if not tokens:
        return FCMResult(ok=False, status="NO_DEVICE", error="User has no active registered devices.")

    if settings.PUSH_MODE.lower() != "live":
        logger.info("[FCM:MOCK] Would send push to %d device(s): title=%r", len(tokens), title)
        return FCMResult(ok=True, status="MOCK", message_id="mock-fcm-id")

    try:
        return await asyncio.to_thread(_send_multicast_sync, tokens, title, body, data)
    except Exception as exc:
        logger.error(f"[FCM] Unexpected send error: {exc}")
        return FCMResult(ok=False, status="FAILED", error=str(exc))
