# backend/src/users/service.py
from __future__ import annotations

import uuid
from typing import Optional

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.exceptions import ConflictError, NotFoundError
from backend.src.common.security import hash_password
from backend.src.users.model import User, UserRole
from backend.src.users.schema import CreateStaffRequest, UpdateMeRequest, normalize_phone


async def get_user_by_id(db: AsyncSession, user_id: uuid.UUID) -> User:
    res = await db.execute(select(User).where(User.id == user_id))
    user = res.scalar_one_or_none()
    if not user:
        raise NotFoundError("User not found.")
    return user


async def find_user_by_identifier(db: AsyncSession, identifier: str) -> Optional[User]:
    clean = identifier.strip()
    email_candidate = clean.lower()
    phone_candidate = normalize_phone(clean)
    res = await db.execute(
        select(User).where(
            or_(
                User.email == email_candidate,
                User.phone == phone_candidate,
            )
        )
    )
    return res.scalar_one_or_none()


async def find_user_by_phone(db: AsyncSession, phone: Optional[str]) -> Optional[User]:
    norm = normalize_phone(phone)
    if not norm:
        return None
    res = await db.execute(select(User).where(User.phone == norm))
    return res.scalar_one_or_none()


async def ensure_unique_contact(
    db: AsyncSession,
    email: Optional[str],
    phone: Optional[str],
    exclude_user_id: Optional[uuid.UUID] = None,
) -> tuple[Optional[str], Optional[str]]:
    clean_email = email.strip().lower() if email and email.strip() else None
    clean_phone = normalize_phone(phone)

    if clean_email:
        q = select(User).where(User.email == clean_email)
        if exclude_user_id:
            q = q.where(User.id != exclude_user_id)
        if (await db.execute(q)).scalar_one_or_none():
            raise ConflictError(f"Email '{clean_email}' is already registered.")

    if clean_phone:
        q = select(User).where(User.phone == clean_phone)
        if exclude_user_id:
            q = q.where(User.id != exclude_user_id)
        if (await db.execute(q)).scalar_one_or_none():
            raise ConflictError(f"Phone '{clean_phone}' is already registered.")

    return clean_email, clean_phone


async def create_user(
    db: AsyncSession,
    *,
    full_name: str,
    email: Optional[str],
    phone: Optional[str],
    password: str,
    role: UserRole,
    city: Optional[str] = None,
) -> User:
    clean_email, clean_phone = await ensure_unique_contact(db, email, phone)
    user = User(
        full_name=full_name.strip(),
        email=clean_email,
        phone=clean_phone,
        password_hash=hash_password(password),
        role=role,
        city=city.strip() if city else None,
        is_active=True,
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)
    return user


async def create_staff_user(db: AsyncSession, req: CreateStaffRequest) -> User:
    return await create_user(
        db,
        full_name=req.full_name,
        email=req.email,
        phone=req.phone,
        password=req.password,
        role=req.role,
        city=req.city,
    )


async def update_me(db: AsyncSession, user: User, req: UpdateMeRequest) -> User:
    new_email = req.email if req.email is not None else user.email
    new_phone = req.phone if req.phone is not None else user.phone
    clean_email, clean_phone = await ensure_unique_contact(
        db,
        new_email,
        new_phone,
        exclude_user_id=user.id,
    )
    if req.full_name is not None:
        user.full_name = req.full_name.strip()
    if req.city is not None:
        user.city = req.city.strip() or None
    if req.email is not None:
        user.email = clean_email
    if req.phone is not None:
        user.phone = clean_phone

    await db.commit()
    await db.refresh(user)
    return user


async def list_users(
    db: AsyncSession,
    role: Optional[UserRole] = None,
    page: int = 1,
    limit: int = 20,
) -> tuple[list[User], int]:
    base_q = select(User)
    count_q = select(func.count(User.id))
    if role:
        base_q = base_q.where(User.role == role)
        count_q = count_q.where(User.role == role)

    total = int((await db.execute(count_q)).scalar_one() or 0)
    rows = (
        await db.execute(
            base_q.order_by(User.created_at.desc())
            .offset((page - 1) * limit)
            .limit(limit)
        )
    ).scalars().all()
    return list(rows), total


async def set_user_active(db: AsyncSession, user_id: uuid.UUID, is_active: bool) -> User:
    user = await get_user_by_id(db, user_id)
    user.is_active = is_active
    await db.commit()
    await db.refresh(user)
    return user
