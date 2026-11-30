# backend/src/dashboard/service.py
from __future__ import annotations

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.ai_pipeline.model import AIAssessment
from backend.src.applications.model import Application
from backend.src.dashboard.schema import CriticalCaseItem, DashboardSummaryResponse
from backend.src.volunteers.model import Volunteer


async def get_dashboard_summary(db: AsyncSession) -> DashboardSummaryResponse:
    total = int((await db.execute(select(func.count(Application.id)))).scalar_one() or 0)

    # Status counts
    status_rows = (
        await db.execute(
            select(Application.workflow_status, func.count(Application.id))
            .group_by(Application.workflow_status)
        )
    ).all()
    by_status = {
        (st.value if hasattr(st, "value") else str(st)): int(cnt)
        for st, cnt in status_rows
    }

    # Source counts (USER_APP vs RECEPTION)
    source_rows = (
        await db.execute(
            select(Application.submission_source, func.count(Application.id))
            .group_by(Application.submission_source)
        )
    ).all()
    by_source = {
        (src.value if hasattr(src, "value") else str(src)): int(cnt)
        for src, cnt in source_rows
    }

    # Severity counts
    sev_rows = (
        await db.execute(
            select(AIAssessment.severity_level, func.count(AIAssessment.id))
            .where(AIAssessment.severity_level.is_not(None))
            .group_by(AIAssessment.severity_level)
        )
    ).all()
    severity_breakdown = {"CRITICAL": 0, "HIGH": 0, "MEDIUM": 0, "LOW": 0}
    for lvl, cnt in sev_rows:
        key = str(lvl).upper()
        severity_breakdown[key] = int(cnt)

    # Crisis counts
    crisis_rows = (
        await db.execute(
            select(Application.crisis_type, func.count(Application.id))
            .where(Application.crisis_type.is_not(None))
            .group_by(Application.crisis_type)
        )
    ).all()
    crisis_breakdown = {str(c): int(cnt) for c, cnt in crisis_rows}

    # Volunteer metrics
    total_vols = int((await db.execute(select(func.count(Volunteer.id)))).scalar_one() or 0)
    avail_vols = int(
        (
            await db.execute(
                select(func.count(Volunteer.id)).where(Volunteer.is_available.is_(True))
            )
        ).scalar_one()
        or 0
    )

    # Top 5 recent HIGH / CRITICAL cases
    crit_rows = (
        await db.execute(
            select(Application, AIAssessment)
            .join(AIAssessment, AIAssessment.application_id == Application.id)
            .where(AIAssessment.severity_level.in_(["HIGH", "CRITICAL"]))
            .order_by(AIAssessment.severity_score.desc(), Application.created_at.desc())
            .limit(5)
        )
    ).all()

    recent_critical = [
        CriticalCaseItem(
            application_id=app.id,
            ticket_id=app.ticket_id,
            applicant_name=app.applicant_name,
            crisis_type=app.crisis_type,
            severity_score=assess.severity_score,
            severity_level=assess.severity_level,
            workflow_status=app.workflow_status.value,
            submission_source=app.submission_source.value,
            location=app.location_normalized or app.location_raw,
        )
        for app, assess in crit_rows
    ]

    return DashboardSummaryResponse(
        total_applications=total,
        by_status=by_status,
        by_source=by_source,
        severity_breakdown=severity_breakdown,
        crisis_breakdown=crisis_breakdown,
        volunteer_metrics={
            "total": total_vols,
            "available": avail_vols,
            "busy": max(0, total_vols - avail_vols),
        },
        recent_critical_cases=recent_critical,
    )
