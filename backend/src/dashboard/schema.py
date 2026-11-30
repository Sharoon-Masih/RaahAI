# backend/src/dashboard/schema.py
from __future__ import annotations

import uuid
from typing import Optional

from pydantic import BaseModel


class CriticalCaseItem(BaseModel):
    application_id: uuid.UUID
    ticket_id: str
    applicant_name: Optional[str] = None
    crisis_type: Optional[str] = None
    severity_score: Optional[float] = None
    severity_level: Optional[str] = None
    workflow_status: str
    submission_source: str
    location: Optional[str] = None


class DashboardSummaryResponse(BaseModel):
    total_applications: int
    by_status: dict[str, int]
    by_source: dict[str, int]
    severity_breakdown: dict[str, int]
    crisis_breakdown: dict[str, int]
    volunteer_metrics: dict[str, int]
    recent_critical_cases: list[CriticalCaseItem]
