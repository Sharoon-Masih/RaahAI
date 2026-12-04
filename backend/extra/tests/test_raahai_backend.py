# backend/tests/test_raahai_backend.py
from __future__ import annotations

import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

import backend.src.database.models_registry  # noqa: F401
from backend.main import app
from backend.src.ai_pipeline.model import AgentTrace, AIAssessment, PipelineStatus
from backend.src.applications.model import Application, SubmissionSource, WorkflowStatus
from backend.src.common import jobs as jobs_module
from backend.src.common.config import normalize_async_database_url, settings
from backend.src.common.dependencies import get_db
from backend.src.common.security import hash_password
from backend.src.database.base import Base
from backend.src.dispatches.model import Dispatch, DispatchRecordStatus
from backend.src.notifications.model import NotificationEvent
from backend.src.users.model import User, UserRole


@pytest.fixture
async def test_session_factory(monkeypatch):
    # Use isolated in-memory SQLite per test and mock LLM + FCM modes
    monkeypatch.setattr(settings, "LLM_MODE", "mock")
    monkeypatch.setattr(settings, "PUSH_MODE", "mock")
    monkeypatch.setattr(settings, "AI_WORKER_ENABLED", False)

    test_engine = create_async_engine(
        "sqlite+aiosqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    async with test_engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    session_factory = async_sessionmaker(
        bind=test_engine,
        class_=AsyncSession,
        expire_on_commit=False,
        autoflush=False,
    )

    # Point AIWorker to the test DB session factory & engine
    monkeypatch.setattr(jobs_module, "AsyncSessionLocal", session_factory)
    monkeypatch.setattr(jobs_module, "engine", test_engine)

    async def override_get_db():
        async with session_factory() as session:
            try:
                yield session
            except Exception:
                await session.rollback()
                raise

    app.dependency_overrides[get_db] = override_get_db
    try:
        yield session_factory
    finally:
        app.dependency_overrides.clear()
        await test_engine.dispose()


@pytest.fixture
async def client(test_session_factory):
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac


async def _seed_staff(session_factory, role: UserRole, email: str, password: str = "StaffPass123!") -> User:
    async with session_factory() as db:
        user = User(
            full_name=f"Test {role.value}",
            email=email,
            phone=f"+92300{uuid.uuid4().int % 10_000_000:07d}",
            password_hash=hash_password(password),
            role=role,
            city="Lahore",
            is_active=True,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)
        return user


def test_database_url_normalization_for_postgres_and_mysql():
    assert normalize_async_database_url("postgresql://u:p@host:5432/db") == "postgresql+asyncpg://u:p@host:5432/db"
    assert normalize_async_database_url("postgres://u:p@host:5432/db") == "postgresql+asyncpg://u:p@host:5432/db"
    assert normalize_async_database_url("mysql://u:p@host:3306/db") == "mysql+aiomysql://u:p@host:3306/db"
    assert normalize_async_database_url("mysql+pymysql://u:p@host:3306/db") == "mysql+aiomysql://u:p@host:3306/db"
    assert normalize_async_database_url("sqlite:///./raahai.db") == "sqlite+aiosqlite:///./raahai.db"


async def test_auth_register_login_refresh_logout_and_rbac(client: AsyncClient, test_session_factory):
    # 1. Applicant registers via User App
    reg = await client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Ayesha Khan",
            "phone": "0300-1112233",
            "email": "ayesha@example.com",
            "password": "Password123!",
            "city": "Karachi",
        },
    )
    assert reg.status_code == 201, reg.text
    tokens = reg.json()
    assert tokens["user"]["role"] == "APPLICANT"
    access = tokens["access_token"]
    refresh = tokens["refresh_token"]

    # 2. Applicant cannot access Reception or Admin routes
    forbidden_res = await client.get(
        "/api/v1/reception/applications",
        headers={"Authorization": f"Bearer {access}"},
    )
    assert forbidden_res.status_code == 403

    # 3. Login via phone works
    login_res = await client.post(
        "/api/v1/auth/login",
        json={"identifier": "03001112233", "password": "Password123!"},
    )
    assert login_res.status_code == 200

    # 4. Refresh token rotation
    ref_res = await client.post("/api/v1/auth/refresh", json={"refresh_token": refresh})
    assert ref_res.status_code == 200
    new_refresh = ref_res.json()["refresh_token"]
    assert new_refresh != refresh

    # Old refresh token must now be rejected
    reuse_res = await client.post("/api/v1/auth/refresh", json={"refresh_token": refresh})
    assert reuse_res.status_code == 401

    # 5. Logout revokes new refresh token
    out_res = await client.post(
        "/api/v1/auth/logout",
        headers={"Authorization": f"Bearer {access}"},
        json={"refresh_token": new_refresh},
    )
    assert out_res.status_code == 200
    after_logout = await client.post("/api/v1/auth/refresh", json={"refresh_token": new_refresh})
    assert after_logout.status_code == 401

    # 6. Admin can create RECEPTION staff account
    await _seed_staff(test_session_factory, UserRole.ADMIN, "admin@raahai.org")
    admin_login = await client.post(
        "/api/v1/auth/login",
        json={"identifier": "admin@raahai.org", "password": "StaffPass123!"},
    )
    admin_token = admin_login.json()["access_token"]
    staff_res = await client.post(
        "/api/v1/users/staff",
        headers={"Authorization": f"Bearer {admin_token}"},
        json={
            "full_name": "Reception Officer",
            "email": "reception@raahai.org",
            "password": "RecPassword123!",
            "role": "RECEPTION",
            "city": "Karachi",
        },
    )
    assert staff_res.status_code == 201
    assert staff_res.json()["role"] == "RECEPTION"


async def test_full_happy_path_user_ai_reception_approve_assign_notify(
    client: AsyncClient, test_session_factory
):
    # Seed reception + applicant
    await _seed_staff(test_session_factory, UserRole.RECEPTION, "rec@raahai.org")
    rec_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "rec@raahai.org", "password": "StaffPass123!"})
    ).json()["access_token"]

    user_reg = await client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Bilal Ahmed",
            "phone": "03219876543",
            "password": "UserPass123!",
            "city": "Karachi",
        },
    )
    user_token = user_reg.json()["access_token"]

    # Register FCM device token for User App
    dev_res = await client.post(
        "/api/v1/notifications/devices",
        headers={"Authorization": f"Bearer {user_token}"},
        json={"fcm_token": "fcm-token-bilal-device-001", "platform": "ANDROID", "device_name": "Pixel 8"},
    )
    assert dev_res.status_code == 201

    # Reception creates 2 volunteers
    v1 = (
        await client.post(
            "/api/v1/volunteers",
            headers={"Authorization": f"Bearer {rec_token}"},
            json={"full_name": "Tariq Karachi", "phone": "03005550001", "city": "Karachi", "area": "Gulshan"},
        )
    ).json()
    v2 = (
        await client.post(
            "/api/v1/volunteers",
            headers={"Authorization": f"Bearer {rec_token}"},
            json={"full_name": "Usman Karachi", "phone": "03005550002", "city": "Karachi", "area": "Clifton"},
        )
    ).json()

    # User submits application
    sub = await client.post(
        "/api/v1/applications",
        headers={"Authorization": f"Bearer {user_token}"},
        json={
            "raw_input": (
                "Mera naam Bilal Ahmed hai, Gulshan Karachi mein rehte hain. "
                "3 bachay hain, khana khatam ho gaya hai aur income 0 hai. Phone: 03219876543"
            )
        },
    )
    assert sub.status_code == 201
    app_id = sub.json()["application_id"]
    ticket_id = sub.json()["ticket_id"]
    assert sub.json()["workflow_status"] == "SUBMITTED"

    # Run queued AI Worker job (runs full 5-agent orchestrator inside job)
    processed = await jobs_module.ai_worker.process_one()
    assert processed is True

    # Reception views detail — sees AI recommendation & PENDING_REVIEW
    rec_detail = await client.get(
        f"/api/v1/reception/applications/{app_id}",
        headers={"Authorization": f"Bearer {rec_token}"},
    )
    assert rec_detail.status_code == 200
    detail_json = rec_detail.json()
    assert detail_json["workflow_status"] == "PENDING_REVIEW"
    assert detail_json["submission_source"] == "USER_APP"
    assert detail_json["ai_assessment"]["severity_score"] >= 8.0
    assert detail_json["ai_assessment"]["recommended_volunteer_id"] == v1["id"]
    assert len(detail_json["agent_traces"]) >= 5

    # Reception approves WITHOUT assigning a volunteer first
    app_no_vol = await client.post(
        f"/api/v1/reception/applications/{app_id}/approve",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"admin_notes": "Verified via phone call."},
    )
    assert app_no_vol.status_code == 200
    assert app_no_vol.json()["workflow_status"] == "APPROVED"
    assert app_no_vol.json()["active_dispatch"] is None

    # User received APPLICATION_APPROVED push notification
    notifs_1 = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {user_token}"})
    ).json()
    assert notifs_1["unread_count"] == 1
    assert notifs_1["data"][0]["event_type"] == "APPLICATION_APPROVED"
    assert notifs_1["data"][0]["delivery_status"] == "MOCK"

    # Reception assigns Volunteer 1 later
    assign_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/assign-volunteer",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"volunteer_id": v1["id"]},
    )
    assert assign_res.status_code == 200
    assert assign_res.json()["workflow_status"] == "ASSIGNED"
    assert assign_res.json()["assigned_volunteer_name"] == "Tariq Karachi"

    # Reassign to Volunteer 2 (tests portable active_application_id constraint + counts)
    reassign_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/assign-volunteer",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"volunteer_id": v2["id"]},
    )
    assert reassign_res.status_code == 200
    assert reassign_res.json()["assigned_volunteer_name"] == "Usman Karachi"

    v1_check = (
        await client.get(f"/api/v1/volunteers/{v1['id']}", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    v2_check = (
        await client.get(f"/api/v1/volunteers/{v2['id']}", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    assert v1_check["active_assignments_count"] == 0
    assert v2_check["active_assignments_count"] == 1

    # Complete case
    comp_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/complete",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"completion_note": "Ration delivered."},
    )
    assert comp_res.status_code == 200
    assert comp_res.json()["workflow_status"] == "COMPLETED"

    # Volunteer count drops back to 0 and User got all notifications
    v2_after = (
        await client.get(f"/api/v1/volunteers/{v2['id']}", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    assert v2_after["active_assignments_count"] == 0

    notifs_final = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {user_token}"})
    ).json()
    events = [n["event_type"] for n in notifs_final["data"]]
    assert "CASE_COMPLETED" in events
    assert "VOLUNTEER_ASSIGNED" in events
    assert "APPLICATION_APPROVED" in events


async def test_ai_objection_auto_notify_and_resubmit_requeues_ai(
    client: AsyncClient, test_session_factory
):
    await _seed_staff(test_session_factory, UserRole.RECEPTION, "rec2@raahai.org")
    rec_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "rec2@raahai.org", "password": "StaffPass123!"})
    ).json()["access_token"]

    user_reg = await client.post(
        "/api/v1/auth/register",
        json={"full_name": "Sana Bibi", "phone": "03331234567", "password": "UserPass123!"},
    )
    user_token = user_reg.json()["access_token"]

    await client.post(
        "/api/v1/notifications/devices",
        headers={"Authorization": f"Bearer {user_token}"},
        json={"fcm_token": "fcm-token-sana-001", "platform": "ANDROID"},
    )

    # Submit incomplete application (no location, no crisis keyword)
    sub = await client.post(
        "/api/v1/applications",
        headers={"Authorization": f"Bearer {user_token}"},
        json={"raw_input": "Mera naam Sana Bibi hai, please madad karein."},
    )
    assert sub.status_code == 201
    app_id = sub.json()["application_id"]
    ticket_id = sub.json()["ticket_id"]

    # Run AI Worker — mock validator flags missing location & crisis_type -> OBJECTION_RAISED
    assert await jobs_module.ai_worker.process_one() is True

    # User views My Applications -> sees OBJECTION_RAISED + reasons
    my_apps = (
        await client.get("/api/v1/applications/my", headers={"Authorization": f"Bearer {user_token}"})
    ).json()
    assert my_apps["data"][0]["workflow_status"] == "OBJECTION_RAISED"
    assert my_apps["data"][0]["objection_source"] == "AI"
    assert len(my_apps["data"][0]["objection_reasons"]) >= 1

    # Auto notification was sent to user
    notifs = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {user_token}"})
    ).json()
    assert notifs["unread_count"] == 1
    assert notifs["data"][0]["event_type"] == "OBJECTION_RAISED"

    # User edits & resubmits with complete details
    resub = await client.patch(
        f"/api/v1/applications/{app_id}/resubmit",
        headers={"Authorization": f"Bearer {user_token}"},
        json={
            "location_text": "Johar Town, Lahore",
            "crisis_type": "food",
            "clarification_note": "Ghar mein khana aur rashan khatam hai, 4 bachay hain.",
        },
    )
    assert resub.status_code == 200
    assert resub.json()["ticket_id"] == ticket_id  # Same ticket preserved
    assert resub.json()["workflow_status"] == "AI_PROCESSING"

    # AI Worker picks up the resubmitted application and runs full orchestrator again
    assert await jobs_module.ai_worker.process_one() is True

    # Now it passes validation and enters Reception PENDING_REVIEW
    rec_detail = (
        await client.get(
            f"/api/v1/reception/applications/{app_id}",
            headers={"Authorization": f"Bearer {rec_token}"},
        )
    ).json()
    assert rec_detail["workflow_status"] == "PENDING_REVIEW"
    assert rec_detail["resubmission_count"] == 1
    assert rec_detail["objection_reasons"] == []
    run_numbers = {t["run_number"] for t in rec_detail["agent_traces"]}
    assert run_numbers == {1, 2}


async def test_reception_source_filtering_and_dashboard_stats(
    client: AsyncClient, test_session_factory
):
    await _seed_staff(test_session_factory, UserRole.RECEPTION, "rec3@raahai.org")
    rec_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "rec3@raahai.org", "password": "StaffPass123!"})
    ).json()["access_token"]

    user_token = (
        await client.post(
            "/api/v1/auth/register",
            json={"full_name": "Ali Raza", "phone": "03451234567", "password": "UserPass123!"},
        )
    ).json()["access_token"]

    # 1 from USER_APP
    await client.post(
        "/api/v1/applications",
        headers={"Authorization": f"Bearer {user_token}"},
        json={"raw_input": "Lahore mein medical emergency hai, hospital ke paise nahi. 03451234567"},
    )
    # 1 from RECEPTION
    rec_sub = await client.post(
        "/api/v1/reception/applications",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={
            "applicant_name": "Walk-in Elderly",
            "phone": "03120009988",
            "location_text": "Multan",
            "crisis_type": "food",
            "description": "Walk-in citizen needs ration support in Multan.",
        },
    )
    assert rec_sub.status_code == 201

    while await jobs_module.ai_worker.process_one():
        pass

    # Filter USER_APP only
    user_only = (
        await client.get(
            "/api/v1/reception/applications?submission_source=USER_APP",
            headers={"Authorization": f"Bearer {rec_token}"},
        )
    ).json()
    assert user_only["pagination"]["total_records"] == 1
    assert user_only["data"][0]["submission_source"] == "USER_APP"

    # Filter RECEPTION only
    rec_only = (
        await client.get(
            "/api/v1/reception/applications?submission_source=RECEPTION",
            headers={"Authorization": f"Bearer {rec_token}"},
        )
    ).json()
    assert rec_only["pagination"]["total_records"] == 1
    assert rec_only["data"][0]["submission_source"] == "RECEPTION"

    # Dashboard summary
    dash = (
        await client.get(
            "/api/v1/dashboard/summary",
            headers={"Authorization": f"Bearer {rec_token}"},
        )
    ).json()
    assert dash["total_applications"] == 2
    assert dash["by_source"]["USER_APP"] == 1
    assert dash["by_source"]["RECEPTION"] == 1


async def test_approve_with_volunteer_manual_objection_reject_and_health(
    client: AsyncClient, test_session_factory
):
    health = await client.get("/health")
    assert health.status_code == 200
    assert health.json()["status"] == "healthy"

    await _seed_staff(test_session_factory, UserRole.RECEPTION, "rec4@raahai.org")
    rec_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "rec4@raahai.org", "password": "StaffPass123!"})
    ).json()["access_token"]

    user_token = (
        await client.post(
            "/api/v1/auth/register",
            json={"full_name": "Zainab Noor", "phone": "03111234567", "password": "UserPass123!"},
        )
    ).json()["access_token"]

    vol = (
        await client.post(
            "/api/v1/volunteers",
            headers={"Authorization": f"Bearer {rec_token}"},
            json={"full_name": "Hamza Lahore", "phone": "03007778899", "city": "Lahore"},
        )
    ).json()

    sub = await client.post(
        "/api/v1/applications",
        headers={"Authorization": f"Bearer {user_token}"},
        json={"raw_input": "Johar Town Lahore mein flood relief madad chahiye. Phone: 03111234567"},
    )
    app_id = sub.json()["application_id"]
    assert await jobs_module.ai_worker.process_one() is True

    # Manual objection by Reception -> OBJECTION_RAISED + notification
    obj_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/raise-objection",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"reasons": ["Please confirm house street number."]},
    )
    assert obj_res.status_code == 200
    assert obj_res.json()["workflow_status"] == "OBJECTION_RAISED"
    assert obj_res.json()["objection_source"] == "RECEPTION"

    # Approve directly WITH volunteer_id -> ASSIGNED
    app_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/approve",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"volunteer_id": vol["id"], "admin_notes": "Approved directly with Hamza."},
    )
    assert app_res.status_code == 200
    assert app_res.json()["workflow_status"] == "ASSIGNED"
    assert app_res.json()["assigned_volunteer_name"] == "Hamza Lahore"

    # Rejecting an assigned case frees volunteer count
    rej_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/reject",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"reason": "Applicant withdrew request."},
    )
    assert rej_res.status_code == 200
    assert rej_res.json()["workflow_status"] == "REJECTED"

    vol_after = (
        await client.get(f"/api/v1/volunteers/{vol['id']}", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    assert vol_after["active_assignments_count"] == 0


async def test_volunteer_option3_task_lifecycle_and_reception_verification(
    client: AsyncClient, test_session_factory
):
    await _seed_staff(test_session_factory, UserRole.RECEPTION, "rec5@raahai.org")
    rec_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "rec5@raahai.org", "password": "StaffPass123!"})
    ).json()["access_token"]

    # Applicant registers + device token
    user_token = (
        await client.post(
            "/api/v1/auth/register",
            json={"full_name": "Farhan Ali", "phone": "03009998877", "password": "UserPass123!"},
        )
    ).json()["access_token"]
    await client.post(
        "/api/v1/notifications/devices",
        headers={"Authorization": f"Bearer {user_token}"},
        json={"fcm_token": "fcm-farhan-001", "platform": "ANDROID"},
    )

    # Reception creates Volunteer WITH login password (role=VOLUNTEER)
    vol_res = await client.post(
        "/api/v1/volunteers",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={
            "full_name": "Salman Field",
            "phone": "03215556677",
            "email": "salman.vol@raahai.org",
            "city": "Karachi",
            "area": "Gulshan",
            "password": "VolPass123!",
        },
    )
    assert vol_res.status_code == 201
    vol = vol_res.json()
    assert vol["user_id"] is not None

    # Create a second volunteer via separate /account endpoint to verify both flows
    vol2 = (
        await client.post(
            "/api/v1/volunteers",
            headers={"Authorization": f"Bearer {rec_token}"},
            json={"full_name": "Imran Backup", "phone": "03215556688", "city": "Karachi"},
        )
    ).json()
    assert vol2["user_id"] is None
    acc_res = await client.post(
        f"/api/v1/volunteers/{vol2['id']}/account",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"password": "Vol2Pass123!"},
    )
    assert acc_res.status_code == 201
    assert acc_res.json()["user_id"] is not None

    # Volunteer 1 logs in and registers FCM device token
    vol_login = await client.post(
        "/api/v1/auth/login",
        json={"identifier": "salman.vol@raahai.org", "password": "VolPass123!"},
    )
    assert vol_login.status_code == 200
    assert vol_login.json()["user"]["role"] == "VOLUNTEER"
    vol_token = vol_login.json()["access_token"]

    await client.post(
        "/api/v1/notifications/devices",
        headers={"Authorization": f"Bearer {vol_token}"},
        json={"fcm_token": "fcm-salman-vol-001", "platform": "ANDROID"},
    )

    # Volunteer 2 logs in for cross-volunteer authorization test
    vol2_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "03215556688", "password": "Vol2Pass123!"})
    ).json()["access_token"]

    # Applicant submits case -> AI worker runs
    sub = await client.post(
        "/api/v1/applications",
        headers={"Authorization": f"Bearer {user_token}"},
        json={"raw_input": "Gulshan Karachi mein khana khatam hai, 4 bachay hain. Phone: 03009998877"},
    )
    app_id = sub.json()["application_id"]
    assert await jobs_module.ai_worker.process_one() is True

    # Reception approves & assigns Volunteer 1 -> Volunteer gets TASK_ASSIGNED_TO_VOLUNTEER push
    app_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/approve",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"volunteer_id": vol["id"]},
    )
    assert app_res.status_code == 200
    assert app_res.json()["workflow_status"] == "ASSIGNED"

    vol_notifs = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {vol_token}"})
    ).json()
    assert vol_notifs["data"][0]["event_type"] == "TASK_ASSIGNED_TO_VOLUNTEER"
    assert vol_notifs["data"][0]["data"]["dispatch_id"] == app_res.json()["active_dispatch"]["id"]

    # Volunteer 1 lists assigned tasks
    tasks_res = await client.get("/api/v1/volunteer/tasks", headers={"Authorization": f"Bearer {vol_token}"})
    assert tasks_res.status_code == 200
    assert tasks_res.json()["pagination"]["total_records"] == 1
    dispatch_id = tasks_res.json()["data"][0]["dispatch_id"]
    assert tasks_res.json()["data"][0]["dispatch_status"] == "ASSIGNED"

    # Volunteer 2 cannot access Volunteer 1's task
    forbidden = await client.get(
        f"/api/v1/volunteer/tasks/{dispatch_id}",
        headers={"Authorization": f"Bearer {vol2_token}"},
    )
    assert forbidden.status_code == 403

    # Volunteer 1 starts task -> IN_PROGRESS
    start_res = await client.post(
        f"/api/v1/volunteer/tasks/{dispatch_id}/start",
        headers={"Authorization": f"Bearer {vol_token}"},
    )
    assert start_res.status_code == 200
    assert start_res.json()["dispatch_status"] == "IN_PROGRESS"
    assert start_res.json()["workflow_status"] == "IN_PROGRESS"

    # Volunteer 1 submits delivery proof/note -> DELIVERY_SUBMITTED (awaiting Reception verification)
    submit_res = await client.post(
        f"/api/v1/volunteer/tasks/{dispatch_id}/submit-completion",
        headers={"Authorization": f"Bearer {vol_token}"},
        json={"delivery_note": "Delivered 1-month ration bag to family.", "proof_url": "https://cdn.raahai.org/proof1.jpg"},
    )
    assert submit_res.status_code == 200
    assert submit_res.json()["dispatch_status"] == "DELIVERY_SUBMITTED"
    assert submit_res.json()["workflow_status"] == "DELIVERY_SUBMITTED"

    # Active assignment count stays 1 until Reception verifies
    v1_mid = (
        await client.get(f"/api/v1/volunteers/{vol['id']}", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    assert v1_mid["active_assignments_count"] == 1

    # Reception reopens task -> back to IN_PROGRESS + Volunteer notified
    reopen_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/reopen-task",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"reason": "Photo proof is blurry, please confirm beneficiary signature."},
    )
    assert reopen_res.status_code == 200
    assert reopen_res.json()["workflow_status"] == "IN_PROGRESS"

    vol_notifs_2 = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {vol_token}"})
    ).json()
    assert vol_notifs_2["data"][0]["event_type"] == "TASK_REOPENED_FOR_VOLUNTEER"
    assert vol_notifs_2["data"][0]["data"]["dispatch_id"] == dispatch_id
    assert "blurry" in vol_notifs_2["data"][0]["data"]["reopen_reason"]

    # Reception also received DELIVERY_SUBMITTED staff notification when volunteer submitted completion
    rec_notifs = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    assert any(n["event_type"] == "DELIVERY_SUBMITTED" and n["data"].get("dispatch_id") == dispatch_id for n in rec_notifs["data"])

    # Volunteer resubmits delivery -> Reception verifies & marks COMPLETED
    resubmit_del = await client.post(
        f"/api/v1/volunteer/tasks/{dispatch_id}/submit-completion",
        headers={"Authorization": f"Bearer {vol_token}"},
        json={"delivery_note": "Uploaded clear signed receipt.", "proof_url": "https://cdn.raahai.org/proof2.jpg"},
    )
    assert resubmit_del.status_code == 200

    verify_res = await client.post(
        f"/api/v1/reception/applications/{app_id}/complete",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"completion_note": "Verified signed receipt and beneficiary confirmation."},
    )
    assert verify_res.status_code == 200
    assert verify_res.json()["workflow_status"] == "COMPLETED"
    assert verify_res.json()["active_dispatch"] is None

    v1_end = (
        await client.get(f"/api/v1/volunteers/{vol['id']}", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    assert v1_end["active_assignments_count"] == 0

    user_notifs = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {user_token}"})
    ).json()
    assert user_notifs["data"][0]["event_type"] == "CASE_COMPLETED"


async def test_phone_e164_crisis_types_proof_upload_public_submit_and_bulk_upload(
    client: AsyncClient, test_session_factory, tmp_path, monkeypatch
):
    from backend.src.common.rate_limit import clear_rate_limits
    from backend.src.users.schema import normalize_phone

    clear_rate_limits()
    monkeypatch.setattr(settings, "UPLOAD_DIR", str(tmp_path / "uploads"))
    monkeypatch.setattr(settings, "PUBLIC_SUBMIT_RATE_LIMIT_PER_HOUR", 2)

    # 1. Phone E.164 normalization
    assert normalize_phone("0300-1112233") == "+923001112233"
    assert normalize_phone("923001112233") == "+923001112233"
    assert normalize_phone("+92 300 111 2233") == "+923001112233"

    # 2. Public submit provisions guest applicant, supports uppercase/new crisis types, and rate-limits
    pub1 = await client.post(
        "/api/v1/public/applications",
        json={
            "applicant_name": "Sultana Bibi",
            "phone": "03123456789",
            "location_text": "Karachi",
            "crisis_type": "SHELTER",
            "family_size": 5,
            "description": "House roof collapsed after rain, need temporary tent.",
        },
    )
    assert pub1.status_code == 201, pub1.text
    pub_ticket = pub1.json()["ticket_id"]

    # Upgrade guest account via normal /auth/register using same phone in +92 format -> keeps prior ticket!
    reg_upgrade = await client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Sultana Bibi Verified",
            "phone": "+923123456789",
            "password": "UserPass123!",
        },
    )
    assert reg_upgrade.status_code == 201, reg_upgrade.text
    sultana_token = reg_upgrade.json()["access_token"]
    my_apps = (
        await client.get("/api/v1/applications/my", headers={"Authorization": f"Bearer {sultana_token}"})
    ).json()
    assert any(a["ticket_id"] == pub_ticket and a["crisis_type"] == "shelter" for a in my_apps["data"])

    # Second public submit succeeds; third hits 429 rate limit
    pub2 = await client.post(
        "/api/v1/public/applications",
        json={
            "phone": "03123456788",
            "location_text": "Lahore",
            "crisis_type": "OTHER",
            "description": "Widow pension paperwork help needed.",
        },
    )
    assert pub2.status_code == 201
    pub3 = await client.post(
        "/api/v1/public/applications",
        json={
            "phone": "03123456787",
            "location_text": "Lahore",
            "description": "Another request.",
        },
    )
    assert pub3.status_code == 429

    # 3. Bulk CSV upload by Reception
    await _seed_staff(test_session_factory, UserRole.RECEPTION, "rec6@raahai.org")
    rec_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "rec6@raahai.org", "password": "StaffPass123!"})
    ).json()["access_token"]

    csv_content = (
        "applicant_name,phone,location,crisis_type,description,family_size,income_monthly\n"
        "Ali Raza,03004445566,Lahore,FOOD,Family needs rations urgently,4,0\n"
        "Bad Row,123,Karachi,food,Invalid short phone,2,0\n"
    ).encode("utf-8")
    bulk_res = await client.post(
        "/api/v1/reception/bulk-upload",
        headers={"Authorization": f"Bearer {rec_token}"},
        files={"file": ("cases.csv", csv_content, "text/csv")},
    )
    assert bulk_res.status_code == 200, bulk_res.text
    bulk_data = bulk_res.json()
    assert bulk_data["total_rows"] == 2
    assert bulk_data["imported_count"] == 1
    assert bulk_data["failed_count"] == 1

    # 4. Volunteer Proof Image Upload
    vol = (
        await client.post(
            "/api/v1/volunteers",
            headers={"Authorization": f"Bearer {rec_token}"},
            json={
                "full_name": "Proof Tester",
                "phone": "03219990001",
                "city": "Lahore",
                "password": "VolPass123!",
            },
        )
    ).json()
    vol_token = (
        await client.post("/api/v1/auth/login", json={"identifier": "03219990001", "password": "VolPass123!"})
    ).json()["access_token"]

    while await jobs_module.ai_worker.process_one():
        pass

    target_app_id = bulk_data["created_tickets"][0]["application_id"]
    app_res = await client.post(
        f"/api/v1/reception/applications/{target_app_id}/approve",
        headers={"Authorization": f"Bearer {rec_token}"},
        json={"volunteer_id": vol["id"]},
    )
    dispatch_id = app_res.json()["active_dispatch"]["id"]

    # Reject fake JPEG payload
    bad_up = await client.post(
        f"/api/v1/volunteer/tasks/{dispatch_id}/upload-proof",
        headers={"Authorization": f"Bearer {vol_token}"},
        files={"file": ("fake.jpg", b"not-a-real-jpeg", "image/jpeg")},
    )
    assert bad_up.status_code == 400

    # Valid PNG magic bytes upload
    png_bytes = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
    ok_up = await client.post(
        f"/api/v1/volunteer/tasks/{dispatch_id}/upload-proof",
        headers={"Authorization": f"Bearer {vol_token}"},
        files={"file": ("proof.png", png_bytes, "image/png")},
    )
    assert ok_up.status_code == 201, ok_up.text
    up_json = ok_up.json()
    assert "/uploads/proofs/" in up_json["proof_url"]
    assert up_json["size_bytes"] == len(png_bytes)

    # 5. AI_FAILED triggers staff notification
    sub_fail = await client.post(
        "/api/v1/applications",
        headers={"Authorization": f"Bearer {sultana_token}"},
        json={"raw_input": "Need help urgently in Karachi."},
    )
    fail_app_id = sub_fail.json()["application_id"]
    with monkeypatch.context() as m:
        async def crash_stage(*_a, **_k):
            raise RuntimeError("Fatal orchestrator crash")
        m.setattr("backend.src.ai_pipeline.orchestrator._run_stage_with_timeout", crash_stage)
        assert await jobs_module.ai_worker.process_one() is True

    rec_notifs = (
        await client.get("/api/v1/notifications", headers={"Authorization": f"Bearer {rec_token}"})
    ).json()
    assert any(
        n["event_type"] == "AI_FAILED" and n["data"].get("application_id") == fail_app_id
        for n in rec_notifs["data"]
    )
