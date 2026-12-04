# backend/src/common/jobs.py
# ============================================================
# Background AI Job Worker (Event-driven + DB Poll fallback).
# Picks QUEUED rows from ai_assessments using FOR UPDATE SKIP LOCKED
# (on PostgreSQL & MySQL 8+) and executes the full 5-agent orchestrator.
# ============================================================

from __future__ import annotations

import asyncio
import logging
import uuid
from typing import Optional

from sqlalchemy import select, update

from backend.src.ai_pipeline.model import AIAssessment, PipelineStatus
from backend.src.ai_pipeline.orchestrator import run_orchestrator_for_application
from backend.src.applications.model import Application, WorkflowStatus
from backend.src.common.config import settings
from backend.src.database.engine import AsyncSessionLocal, engine

logger = logging.getLogger(__name__)


class AIWorker:
    def __init__(self) -> None:
        self._wakeup = asyncio.Event()
        self._stop_requested = False
        self._task: Optional[asyncio.Task] = None

    def notify_new_job(self) -> None:
        """Wake up the background worker immediately when an application is queued."""
        self._wakeup.set()

    async def start(self) -> None:
        if not settings.AI_WORKER_ENABLED:
            logger.info("[AIWorker] Disabled via AI_WORKER_ENABLED=false.")
            return
        if self._task is not None and not self._task.done():
            return

        self._stop_requested = False
        await self._recover_stuck_jobs()
        self._task = asyncio.create_task(self._worker_loop(), name="raahai-ai-worker")
        logger.info(
            "[AIWorker] Started (poll_interval=%.1fs, dialect=%s).",
            settings.AI_WORKER_POLL_INTERVAL_SEC,
            engine.dialect.name,
        )

    async def stop(self) -> None:
        self._stop_requested = True
        self._wakeup.set()
        if self._task is not None:
            try:
                await asyncio.wait_for(self._task, timeout=10.0)
            except asyncio.TimeoutError:
                self._task.cancel()
            except asyncio.CancelledError:
                pass
            self._task = None
        logger.info("[AIWorker] Stopped.")

    async def _recover_stuck_jobs(self) -> None:
        """Reset any jobs left in RUNNING state (e.g. after unclean shutdown) back to QUEUED."""
        try:
            async with AsyncSessionLocal() as db:
                res = await db.execute(
                    update(AIAssessment)
                    .where(AIAssessment.pipeline_status == PipelineStatus.RUNNING)
                    .values(pipeline_status=PipelineStatus.QUEUED, pipeline_stage="recovered")
                )
                await db.commit()
                if res.rowcount:
                    logger.warning("[AIWorker] Recovered %d stuck RUNNING job(s).", res.rowcount)
        except Exception as exc:
            logger.error("[AIWorker] Stuck job recovery failed: %s", exc)

    async def _claim_next_job(self) -> Optional[uuid.UUID]:
        """Atomically claim one QUEUED assessment and mark it RUNNING."""
        async with AsyncSessionLocal() as db:
            stmt = (
                select(AIAssessment)
                .where(AIAssessment.pipeline_status == PipelineStatus.QUEUED)
                .order_by(AIAssessment.queued_at.asc())
                .limit(1)
            )
            if engine.dialect.name in ("postgresql", "mysql"):
                stmt = stmt.with_for_update(skip_locked=True)

            assessment = (await db.execute(stmt)).scalar_one_or_none()
            if assessment is None:
                return None

            app = (
                await db.execute(
                    select(Application).where(Application.id == assessment.application_id)
                )
            ).scalar_one_or_none()

            if app is None or app.workflow_status not in (
                WorkflowStatus.SUBMITTED,
                WorkflowStatus.AI_PROCESSING,
                WorkflowStatus.OBJECTION_RAISED,
            ):
                assessment.pipeline_status = PipelineStatus.COMPLETED
                assessment.pipeline_stage = "skipped_manual_triage"
                await db.commit()
                return None

            assessment.pipeline_status = PipelineStatus.RUNNING
            assessment.pipeline_stage = "running"
            app.workflow_status = WorkflowStatus.AI_PROCESSING

            await db.commit()
            return assessment.application_id

    async def process_one(self) -> bool:
        """Claim and process a single queued job. Returns True if a job was processed."""
        app_id = await self._claim_next_job()
        if app_id is None:
            return False

        async with AsyncSessionLocal() as db:
            await run_orchestrator_for_application(db, app_id)
        return True

    async def _worker_loop(self) -> None:
        while not self._stop_requested:
            try:
                processed = await self.process_one()
                if processed:
                    # Immediately check if more queued jobs are waiting
                    continue
            except asyncio.CancelledError:
                break
            except Exception as exc:
                logger.exception("[AIWorker] Loop error: %s", exc)

            self._wakeup.clear()
            try:
                await asyncio.wait_for(
                    self._wakeup.wait(),
                    timeout=settings.AI_WORKER_POLL_INTERVAL_SEC,
                )
            except asyncio.TimeoutError:
                pass
            except asyncio.CancelledError:
                break


ai_worker = AIWorker()
