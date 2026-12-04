# backend/src/common/config.py
# ============================================================
# Central application configuration using Pydantic BaseSettings.
# Supports PostgreSQL (asyncpg), MySQL (aiomysql), and SQLite (tests).
# ============================================================

from __future__ import annotations

from functools import lru_cache
from pathlib import Path
from typing import Optional

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_BACKEND_DIR = Path(__file__).resolve().parent.parent.parent
_ROOT_DIR = _BACKEND_DIR.parent


def normalize_async_database_url(url: str) -> str:
    """Ensure SQLAlchemy URL uses the right async driver for Postgres, MySQL, or SQLite."""
    raw = (url or "").strip()
    if raw.startswith("postgres://"):
        return "postgresql+asyncpg://" + raw[len("postgres://"):]
    if raw.startswith("postgresql://"):
        return "postgresql+asyncpg://" + raw[len("postgresql://"):]
    if raw.startswith("postgresql+psycopg2://"):
        return "postgresql+asyncpg://" + raw[len("postgresql+psycopg2://"):]
    if raw.startswith("mysql://"):
        return "mysql+aiomysql://" + raw[len("mysql://"):]
    if raw.startswith("mysql+pymysql://"):
        return "mysql+aiomysql://" + raw[len("mysql+pymysql://"):]
    if raw.startswith("sqlite://") and not raw.startswith("sqlite+aiosqlite://"):
        return "sqlite+aiosqlite://" + raw[len("sqlite://"):]
    return raw


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=(str(_ROOT_DIR / ".env"), str(_BACKEND_DIR / ".env")),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # ── App ──────────────────────────────────────────────────
    APP_NAME: str = "RaahAI"
    ORG_NAME: str = "RaahAI Welfare Foundation"
    APP_ENV: str = "development"
    DEBUG: bool = True
    API_PREFIX: str = "/api/v1"

    # ── Relational Database (PostgreSQL / MySQL / SQLite) ────
    DATABASE_URL: str = "sqlite+aiosqlite:///./raahai.db"
    DB_ECHO: bool = False
    DB_POOL_SIZE: int = 10
    DB_MAX_OVERFLOW: int = 20

    # ── JWT Auth ─────────────────────────────────────────────
    JWT_SECRET_KEY: str = "dev-secret-change-in-production-min-32-chars"
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60
    REFRESH_TOKEN_EXPIRE_DAYS: int = 30

    # ── Gemini AI ────────────────────────────────────────────
    GEMINI_API_KEY: str = ""
    GEMINI_MODEL: str = "gemini-3.1-flash-lite"
    LLM_MODE: str = "live"
    GEMINI_AGENTS: str = "intake,validation,severity,action,dispatch"
    GEMINI_MAX_CONCURRENT: int = 3
    GEMINI_MIN_SPACING_SEC: float = 0.5
    GEMINI_CALL_TIMEOUT_SEC: float = 10.0
    GEMINI_TOTAL_BUDGET_SEC: float = 22.0
    PIPELINE_STAGE_TIMEOUT_SEC: float = 30.0
    MAX_AI_RESUBMISSIONS: int = 3

    # ── Background AI Worker ─────────────────────────────────
    AI_WORKER_ENABLED: bool = True
    AI_WORKER_POLL_INTERVAL_SEC: float = 5.0

    # ── Push Notifications (FCM ONLY — No Firestore) ─────────
    PUSH_MODE: str = "mock"
    FCM_CREDENTIALS_PATH: Optional[str] = None

    # ── File Storage & Public Rate Limits ────────────────────
    STORAGE_MODE: str = "local"
    UPLOAD_DIR: str = str(_BACKEND_DIR / "uploads")
    MAX_PROOF_UPLOAD_BYTES: int = 10 * 1024 * 1024
    PUBLIC_SUBMIT_RATE_LIMIT_PER_HOUR: int = 10

    @field_validator("DATABASE_URL", mode="before")
    @classmethod
    def _normalize_db_url(cls, v: str) -> str:
        return normalize_async_database_url(v)

    @property
    def is_production(self) -> bool:
        return self.APP_ENV.lower() == "production"

    @property
    def db_dialect(self) -> str:
        url = self.DATABASE_URL.lower()
        if url.startswith("postgresql"):
            return "postgresql"
        if url.startswith("mysql"):
            return "mysql"
        return "sqlite"


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
