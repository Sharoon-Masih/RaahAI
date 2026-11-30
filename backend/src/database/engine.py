# backend/src/database/engine.py
# ============================================================
# Async SQLAlchemy Engine & Session Factory
# Supports PostgreSQL (asyncpg), MySQL (aiomysql), and SQLite (aiosqlite).
# ============================================================

from __future__ import annotations

from typing import AsyncGenerator

from sqlalchemy import text
from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.pool import NullPool

from backend.src.common.config import settings


def create_engine_for_url(database_url: str | None = None) -> AsyncEngine:
    url = database_url or settings.DATABASE_URL
    is_sqlite = url.lower().startswith("sqlite")

    if is_sqlite:
        return create_async_engine(
            url,
            echo=settings.DB_ECHO,
            connect_args={"check_same_thread": False},
            poolclass=NullPool,
        )

    # PostgreSQL & MySQL connection pooling
    # pool_recycle=1800 prevents MySQL 'MySQL server has gone away' timeouts
    return create_async_engine(
        url,
        echo=settings.DB_ECHO,
        pool_size=settings.DB_POOL_SIZE,
        max_overflow=settings.DB_MAX_OVERFLOW,
        pool_pre_ping=True,
        pool_recycle=1800,
    )


engine: AsyncEngine = create_engine_for_url()

AsyncSessionLocal = async_sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
    autoflush=False,
)


async def get_db_session() -> AsyncGenerator[AsyncSession, None]:
    """FastAPI dependency yielding an async SQLAlchemy session."""
    async with AsyncSessionLocal() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise


async def check_database_health() -> tuple[bool, str]:
    """Execute lightweight SELECT 1 health probe against the active RDBMS."""
    try:
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1"))
        return True, f"connected ({engine.dialect.name})"
    except Exception as exc:
        return False, str(exc)


async def init_db_tables() -> None:
    """Create tables if needed (primarily for local SQLite quickstart/tests; use Alembic for Postgres/MySQL)."""
    from backend.src.database.base import Base
    # Ensure all models are imported before metadata.create_all
    import backend.src.database.models_registry  # noqa: F401

    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
