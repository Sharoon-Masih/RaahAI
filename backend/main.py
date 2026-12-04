# backend/main.py
# ============================================================
# RaahAI FastAPI Backend — Modular RDBMS Application Entrypoint
# Supports PostgreSQL & MySQL (SQLAlchemy 2.0 Async + Alembic)
# Background AIWorker executes the 5-agent sequential pipeline.
# ============================================================

from __future__ import annotations

import utils.net
import utils.clients
import utils.http_session
import utils.transport
import utils.session
import logging
import sys
from contextlib import asynccontextmanager

import structlog
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from backend.src.ai_pipeline.gemini_client import initialize_gemini
from backend.src.applications.router import public_router as public_applications_router
from backend.src.applications.router import router as applications_router
from backend.src.auth.router import router as auth_router
from backend.src.common.config import settings
from backend.src.common.exceptions import register_exception_handlers
from backend.src.common.jobs import ai_worker
from backend.src.common.storage import ensure_upload_dirs
from backend.src.dashboard.router import router as dashboard_router
from backend.src.database.engine import check_database_health, engine, init_db_tables
from backend.src.dispatches.router import router as volunteer_tasks_router
from backend.src.notifications.router import router as notifications_router
from backend.src.reception.router import reception_root_router
from backend.src.reception.router import router as reception_router
from backend.src.users.router import router as users_router
from backend.src.volunteers.router import router as volunteers_router

structlog.configure(
    processors=[
        structlog.stdlib.add_log_level,
        structlog.processors.TimeStamper(fmt="iso"),
        structlog.processors.JSONRenderer(),
    ],
    wrapper_class=structlog.make_filtering_bound_logger(logging.INFO),
    logger_factory=structlog.PrintLoggerFactory(file=sys.stdout),
)

logger = structlog.get_logger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info(
        "Starting RaahAI backend...",
        env=settings.APP_ENV,
        db_dialect=settings.db_dialect,
        llm_mode=settings.LLM_MODE,
        push_mode=settings.PUSH_MODE,
    )

    if not settings.is_production and settings.db_dialect == "sqlite":
        await init_db_tables()

    db_ok, db_msg = await check_database_health()
    if not db_ok:
        logger.error("Database health probe failed on startup", detail=db_msg)
    else:
        logger.info("Database connected", detail=db_msg)

    initialize_gemini()
    ensure_upload_dirs()
    await ai_worker.start()

    yield

    await ai_worker.stop()
    await engine.dispose()
    logger.info("RaahAI backend shut down cleanly.")


app = FastAPI(
    title="RaahAI Backend API",
    description=(
        "Modular FastAPI backend for RaahAI (Single-NGO User App + Reception/Admin App) "
        "powered by PostgreSQL/MySQL, a queued 5-agent AI orchestrator, and FCM push notifications."
    ),
    version="2.0.0",
    docs_url="/docs",
    redoc_url="/redoc",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["*"],
)

register_exception_handlers(app)

ensure_upload_dirs()
app.mount("/uploads", StaticFiles(directory=settings.UPLOAD_DIR), name="uploads")

app.include_router(auth_router, prefix=settings.API_PREFIX)
app.include_router(users_router, prefix=settings.API_PREFIX)
app.include_router(applications_router, prefix=settings.API_PREFIX)
app.include_router(public_applications_router, prefix=settings.API_PREFIX)
app.include_router(reception_router, prefix=settings.API_PREFIX)
app.include_router(reception_root_router, prefix=settings.API_PREFIX)
app.include_router(volunteers_router, prefix=settings.API_PREFIX)
app.include_router(volunteer_tasks_router, prefix=settings.API_PREFIX)
app.include_router(notifications_router, prefix=settings.API_PREFIX)
app.include_router(dashboard_router, prefix=settings.API_PREFIX)


@app.get("/", tags=["Health"])
async def root() -> dict:
    return {
        "system": settings.APP_NAME,
        "org": settings.ORG_NAME,
        "version": "2.0.0",
        "status": "operational",
        "database_dialect": settings.db_dialect,
        "pipeline": "Intake → Validation → Severity&Impact → Action → DispatchRecommendation",
    }


@app.get("/health", tags=["Health"])
async def health_check() -> dict:
    db_ok, db_msg = await check_database_health()
    return {
        "status": "healthy" if db_ok else "degraded",
        "database": db_msg,
        "env": settings.APP_ENV,
        "llm_mode": settings.LLM_MODE,
        "push_mode": settings.PUSH_MODE,
    }
