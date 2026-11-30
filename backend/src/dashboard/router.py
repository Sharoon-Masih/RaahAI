# backend/src/dashboard/router.py
from __future__ import annotations

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.dependencies import get_db, require_roles
from backend.src.dashboard import service
from backend.src.dashboard.schema import DashboardSummaryResponse
from backend.src.users.model import User, UserRole

router = APIRouter(prefix="/dashboard", tags=["Dashboard"])


@router.get(
    "/summary",
    response_model=DashboardSummaryResponse,
    summary="Reception/Admin: aggregated SQL dashboard statistics",
)
async def get_summary(
    _: User = Depends(require_roles(UserRole.RECEPTION, UserRole.ADMIN)),
    db: AsyncSession = Depends(get_db),
) -> DashboardSummaryResponse:
    return await service.get_dashboard_summary(db)
