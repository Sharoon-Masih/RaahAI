# backend/src/volunteers/service.py
from __future__ import annotations

import uuid
from typing import Optional

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from backend.src.common.exceptions import ConflictError, NotFoundError
from backend.src.common.security import hash_password
from backend.src.users.model import User, UserRole
from backend.src.users.schema import normalize_phone
from backend.src.users.service import ensure_unique_contact
from backend.src.volunteers.model import Volunteer
from backend.src.volunteers.schema import (
    CreateVolunteerAccountRequest,
    CreateVolunteerRequest,
    UpdateVolunteerRequest,
)


async def get_volunteer_by_id(db: AsyncSession, volunteer_id: uuid.UUID) -> Volunteer:
    res = await db.execute(select(Volunteer).where(Volunteer.id == volunteer_id))
    vol = res.scalar_one_or_none()
    if not vol:
        raise NotFoundError(f"Volunteer '{volunteer_id}' not found.")
    return vol


async def get_volunteer_by_user_id(db: AsyncSession, user_id: uuid.UUID) -> Volunteer:
    res = await db.execute(select(Volunteer).where(Volunteer.user_id == user_id))
    vol = res.scalar_one_or_none()
    if not vol:
        raise NotFoundError("Volunteer profile linked to this user account was not found.")
    return vol


async def _create_volunteer_user(
    db: AsyncSession,
    *,
    full_name: str,
    email: Optional[str],
    phone: str,
    city: str,
    password: str,
) -> User:
    clean_email, clean_phone = await ensure_unique_contact(db, email, phone)
    user = User(
        full_name=full_name,
        email=clean_email,
        phone=clean_phone,
        password_hash=hash_password(password),
        role=UserRole.VOLUNTEER,
        city=city,
        is_active=True,
    )
    db.add(user)
    await db.flush()
    return user


async def create_volunteer(
    db: AsyncSession,
    req: CreateVolunteerRequest,
    created_by_id: Optional[uuid.UUID] = None,
) -> Volunteer:
    clean_phone = normalize_phone(req.phone)
    if not clean_phone:
        raise ConflictError("Valid phone number is required.")

    existing = (
        await db.execute(select(Volunteer).where(Volunteer.phone == clean_phone))
    ).scalar_one_or_none()
    if existing:
        raise ConflictError(f"Volunteer with phone '{clean_phone}' already exists.")

    clean_email = req.email.strip().lower() if req.email else None
    linked_user_id: Optional[uuid.UUID] = None
    if req.password:
        user = await _create_volunteer_user(
            db,
            full_name=req.full_name.strip(),
            email=clean_email,
            phone=clean_phone,
            city=req.city.strip(),
            password=req.password,
        )
        linked_user_id = user.id

    vol = Volunteer(
        user_id=linked_user_id,
        full_name=req.full_name.strip(),
        phone=clean_phone,
        email=clean_email,
        city=req.city.strip(),
        area=req.area.strip() if req.area else None,
        skills=[s.strip() for s in req.skills if s.strip()],
        is_available=req.is_available,
        active_assignments_count=0,
        created_by_id=created_by_id,
    )
    db.add(vol)
    await db.commit()
    await db.refresh(vol)
    return vol


async def create_volunteer_login_account(
    db: AsyncSession,
    volunteer_id: uuid.UUID,
    req: CreateVolunteerAccountRequest,
) -> Volunteer:
    vol = await get_volunteer_by_id(db, volunteer_id)
    if vol.user_id is not None:
        raise ConflictError("Volunteer already has a linked login account.")

    user = await _create_volunteer_user(
        db,
        full_name=vol.full_name,
        email=vol.email,
        phone=vol.phone,
        city=vol.city,
        password=req.password,
    )
    vol.user_id = user.id
    await db.commit()
    await db.refresh(vol)
    return vol


async def list_volunteers(
    db: AsyncSession,
    *,
    city: Optional[str] = None,
    available: Optional[bool] = None,
    search: Optional[str] = None,
    page: int = 1,
    limit: int = 20,
) -> tuple[list[Volunteer], int]:
    filters = []
    if city:
        filters.append(func.lower(Volunteer.city).contains(city.strip().lower()))
    if available is not None:
        filters.append(Volunteer.is_available == available)
    if search:
        term = f"%{search.strip().lower()}%"
        filters.append(
            or_(
                func.lower(Volunteer.full_name).like(term),
                func.lower(Volunteer.city).like(term),
                func.lower(func.coalesce(Volunteer.area, "")).like(term),
                Volunteer.phone.like(f"%{search.strip()}%"),
            )
        )

    count_q = select(func.count(Volunteer.id)).where(*filters)
    total = int((await db.execute(count_q)).scalar_one() or 0)

    rows = (
        await db.execute(
            select(Volunteer)
            .where(*filters)
            .order_by(
                Volunteer.is_available.desc(),
                Volunteer.active_assignments_count.asc(),
                Volunteer.created_at.desc(),
            )
            .offset((page - 1) * limit)
            .limit(limit)
        )
    ).scalars().all()

    return list(rows), total


async def update_volunteer(
    db: AsyncSession,
    volunteer_id: uuid.UUID,
    req: UpdateVolunteerRequest,
) -> Volunteer:
    vol = await get_volunteer_by_id(db, volunteer_id)

    if req.phone is not None:
        clean_phone = normalize_phone(req.phone)
        if not clean_phone:
            raise ConflictError("Phone cannot be empty.")
        dup = (
            await db.execute(
                select(Volunteer).where(Volunteer.phone == clean_phone, Volunteer.id != volunteer_id)
            )
        ).scalar_one_or_none()
        if dup:
            raise ConflictError(f"Another volunteer already uses phone '{clean_phone}'.")
        vol.phone = clean_phone

    if req.full_name is not None:
        vol.full_name = req.full_name.strip()
    if req.email is not None:
        vol.email = req.email.strip().lower() or None
    if req.city is not None:
        vol.city = req.city.strip()
    if req.area is not None:
        vol.area = req.area.strip() or None
    if req.skills is not None:
        vol.skills = [s.strip() for s in req.skills if s.strip()]
    if req.is_available is not None:
        vol.is_available = req.is_available

    await db.commit()
    await db.refresh(vol)
    return vol


async def delete_or_deactivate_volunteer(db: AsyncSession, volunteer_id: uuid.UUID) -> dict:
    vol = await get_volunteer_by_id(db, volunteer_id)
    if vol.active_assignments_count > 0:
        raise ConflictError("Cannot remove volunteer with active assigned cases. Reassign first.")
    vol.is_available = False
    await db.commit()
    return {"success": True, "message": f"Volunteer '{vol.full_name}' marked unavailable."}
