# backend/src/common/rate_limit.py
# ============================================================
# Lightweight in-memory sliding-window IP rate limiter.
# Used for unauthenticated public submission endpoint.
# ============================================================

from __future__ import annotations

import time
from collections import defaultdict, deque

from fastapi import Request, status

from backend.src.common.config import settings
from backend.src.common.exceptions import AppError

_REQUEST_BUCKETS: dict[str, deque[float]] = defaultdict(deque)


def clear_rate_limits() -> None:
    _REQUEST_BUCKETS.clear()


def enforce_public_submit_rate_limit(request: Request) -> None:
    limit = max(1, settings.PUBLIC_SUBMIT_RATE_LIMIT_PER_HOUR)
    window_sec = 3600.0
    now = time.monotonic()

    forwarded_for = request.headers.get("x-forwarded-for")
    if forwarded_for:
        client_ip = forwarded_for.split(",")[0].strip()
    elif request.client and request.client.host:
        client_ip = request.client.host
    else:
        client_ip = "unknown"

    bucket = _REQUEST_BUCKETS[client_ip]
    cutoff = now - window_sec
    while bucket and bucket[0] < cutoff:
        bucket.popleft()

    if len(bucket) >= limit:
        raise AppError(
            f"Rate limit exceeded ({limit} submissions per hour). Please try again later.",
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            code="RATE_LIMIT_EXCEEDED",
        )
    bucket.append(now)
