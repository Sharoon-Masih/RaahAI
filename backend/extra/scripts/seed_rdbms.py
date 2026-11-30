# scripts/seed_rdbms.py
# ============================================================
# Seeds initial ADMIN, RECEPTION, sample APPLICANT, and VOLUNTEERS
# into the configured PostgreSQL, MySQL, or SQLite database.
# Run from project root:
#   .venv\Scripts\python.exe backend\extra\scripts\seed_rdbms.py
# ============================================================

from __future__ import annotations

import asyncio
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent.parent))

from sqlalchemy import select

import backend.src.database.models_registry  # noqa: F401
from backend.src.common.security import hash_password
from backend.src.database.engine import AsyncSessionLocal, init_db_tables
from backend.src.users.model import User, UserRole
from backend.src.volunteers.model import Volunteer


async def seed() -> None:
    await init_db_tables()

    async with AsyncSessionLocal() as db:
        # 1. Admin user
        admin = (
            await db.execute(select(User).where(User.email == "admin@raahai.org"))
        ).scalar_one_or_none()
        if not admin:
            admin = User(
                full_name="RaahAI Admin",
                email="admin@raahai.org",
                phone="+923000000001",
                password_hash=hash_password("Admin@123"),
                role=UserRole.ADMIN,
                city="Lahore",
                is_active=True,
            )
            db.add(admin)

        # 2. Reception user
        reception = (
            await db.execute(select(User).where(User.email == "reception@raahai.org"))
        ).scalar_one_or_none()
        if not reception:
            reception = User(
                full_name="RaahAI Reception Desk",
                email="reception@raahai.org",
                phone="+923000000002",
                password_hash=hash_password("Reception@123"),
                role=UserRole.RECEPTION,
                city="Karachi",
                is_active=True,
            )
            db.add(reception)

        # 3. Sample Applicant
        applicant = (
            await db.execute(select(User).where(User.phone == "+923001112233"))
        ).scalar_one_or_none()
        if not applicant:
            applicant = User(
                full_name="Ahmed Raza",
                email="ahmed@example.com",
                phone="+923001112233",
                password_hash=hash_password("User@123"),
                role=UserRole.APPLICANT,
                city="Karachi",
                is_active=True,
            )
            db.add(applicant)

        await db.flush()

        # 4. Sample Volunteers (first volunteer also gets VOLUNTEER login account)
        vol_user = (
            await db.execute(select(User).where(User.email == "tariq.vol@raahai.org"))
        ).scalar_one_or_none()
        if not vol_user:
            vol_user = User(
                full_name="Tariq Mahmood",
                email="tariq.vol@raahai.org",
                phone="+923211000001",
                password_hash=hash_password("Volunteer@123"),
                role=UserRole.VOLUNTEER,
                city="Karachi",
                is_active=True,
            )
            db.add(vol_user)
            await db.flush()

        sample_vols = [
            ("Tariq Mahmood", "+923211000001", "Karachi", "Gulshan-e-Iqbal", ["food", "flood_relief"], vol_user.id),
            ("Dr. Hina Siddiqui", "+923211000002", "Lahore", "Johar Town", ["medical", "urdu"], None),
            ("Bilal Qureshi", "+923211000003", "Islamabad", "G-10", ["emergency_cash", "education"], None),
        ]
        for name, phone, city, area, skills, linked_uid in sample_vols:
            exists = (
                await db.execute(select(Volunteer).where(Volunteer.phone == phone))
            ).scalar_one_or_none()
            if not exists:
                db.add(
                    Volunteer(
                        user_id=linked_uid,
                        full_name=name,
                        phone=phone,
                        city=city,
                        area=area,
                        skills=skills,
                        is_available=True,
                        created_by_id=admin.id,
                    )
                )

        await db.commit()
        print("Seed completed successfully.")
        print("  Admin     : admin@raahai.org / Admin@123")
        print("  Reception : reception@raahai.org / Reception@123")
        print("  Volunteer : tariq.vol@raahai.org / Volunteer@123")
        print("  Applicant : +923001112233 (or ahmed@example.com) / User@123")


if __name__ == "__main__":
    asyncio.run(seed())
