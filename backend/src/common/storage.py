# backend/src/common/storage.py
# ============================================================
# Proof Image Storage Helper (STORAGE_MODE=local).
# Validates MIME type, magic bytes, and size before persisting.
# ============================================================

from __future__ import annotations

import asyncio
import uuid
from dataclasses import dataclass
from pathlib import Path

from fastapi import UploadFile

from backend.src.common.config import settings
from backend.src.common.exceptions import AppError

ALLOWED_IMAGE_TYPES: dict[str, str] = {
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
}


@dataclass
class StoredProofFile:
    proof_url: str
    filename: str
    content_type: str
    size_bytes: int


def _has_valid_image_magic(data: bytes, content_type: str) -> bool:
    if content_type in ("image/jpeg", "image/jpg"):
        return data.startswith(b"\xff\xd8\xff")
    if content_type == "image/png":
        return data.startswith(b"\x89PNG\r\n\x1a\n")
    if content_type == "image/webp":
        return len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP"
    return False


def ensure_upload_dirs() -> Path:
    proofs_dir = Path(settings.UPLOAD_DIR) / "proofs"
    proofs_dir.mkdir(parents=True, exist_ok=True)
    return proofs_dir


async def save_proof_image(
    file: UploadFile,
    *,
    dispatch_id: uuid.UUID,
    base_url: str,
) -> StoredProofFile:
    content_type = (file.content_type or "").strip().lower()
    if content_type not in ALLOWED_IMAGE_TYPES:
        raise AppError(
            "Unsupported image type. Allowed: image/jpeg, image/png, image/webp."
        )

    data = await file.read()
    size_bytes = len(data)
    if size_bytes == 0:
        raise AppError("Uploaded image file is empty.")
    if size_bytes > settings.MAX_PROOF_UPLOAD_BYTES:
        max_mb = settings.MAX_PROOF_UPLOAD_BYTES // (1024 * 1024)
        raise AppError(f"Image exceeds maximum allowed size of {max_mb}MB.")

    if not _has_valid_image_magic(data, content_type):
        raise AppError("File content does not match declared image format.")

    ext = ALLOWED_IMAGE_TYPES[content_type]
    safe_name = f"disp_{dispatch_id.hex[:12]}_{uuid.uuid4().hex[:8]}{ext}"
    proofs_dir = ensure_upload_dirs()
    target_path = proofs_dir / safe_name

    await asyncio.to_thread(target_path.write_bytes, data)

    clean_base = base_url.rstrip("/")
    normalized_ct = "image/jpeg" if content_type == "image/jpg" else content_type
    return StoredProofFile(
        proof_url=f"{clean_base}/uploads/proofs/{safe_name}",
        filename=safe_name,
        content_type=normalized_ct,
        size_bytes=size_bytes,
    )
