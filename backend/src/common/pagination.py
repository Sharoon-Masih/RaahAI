# backend/src/common/pagination.py
# ============================================================
# Shared pagination metadata schema and helper.
# ============================================================

from __future__ import annotations

from typing import Generic, List, TypeVar

from pydantic import BaseModel

T = TypeVar("T")


class PaginationMeta(BaseModel):
    page: int
    limit: int
    total_records: int
    total_pages: int
    has_next: bool
    has_prev: bool


class PaginatedResponse(BaseModel, Generic[T]):
    pagination: PaginationMeta
    data: List[T]


def build_pagination_meta(page: int, limit: int, total_records: int) -> PaginationMeta:
    total_pages = (total_records + limit - 1) // limit if total_records > 0 else 0
    return PaginationMeta(
        page=page,
        limit=limit,
        total_records=total_records,
        total_pages=total_pages,
        has_next=page < total_pages,
        has_prev=page > 1 and total_pages > 0,
    )
