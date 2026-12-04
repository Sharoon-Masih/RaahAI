# backend/src/database/types.py
# ============================================================
# Portable SQLAlchemy column types that work identically on:
#   - PostgreSQL (native UUID, JSONB)
#   - MySQL 8+   (CHAR(36) UUID, native JSON)
#   - SQLite     (CHAR(36) UUID, JSON)
# ============================================================

from __future__ import annotations

from enum import Enum as PyEnum

from sqlalchemy import Enum as SAEnum
from sqlalchemy import JSON, Uuid
from sqlalchemy.dialects.postgresql import JSONB

PortableUUID = Uuid(as_uuid=True)
PortableJSON = JSON().with_variant(JSONB(), "postgresql")


def portable_enum(enum_cls: type[PyEnum], name: str, length: int = 40) -> SAEnum:
    """
    Use non-native VARCHAR-backed Enum so schema migrations behave uniformly
    on both PostgreSQL and MySQL without ENUM ALTER TYPE lock-in.
    """
    return SAEnum(
        enum_cls,
        name=name,
        native_enum=False,
        create_constraint=False,
        length=length,
        values_callable=lambda obj: [e.value for e in obj],
    )
