# RaahAI — Autonomous NGO Case Intelligence & Dispatch Platform (v2.0)

> **Insight → Validate → Prioritize → Recommend → Verify → Deliver**

RaahAI is a single-NGO humanitarian case management and dispatch platform powered by a **modular FastAPI backend**, **dual-RDBMS support (PostgreSQL & MySQL 8+)**, a **queued 5-agent Gemini AI pipeline**, **human-in-the-loop Reception review**, **volunteer delivery verification**, and **FCM mobile push notifications**.

---

## Key Highlights

- **Single-NGO, Role-Based Architecture (`JWT + RBAC`):**
  - **`APPLICANT` (User App):** Register/login (phone or email), submit help requests (English, Urdu, Roman Urdu), track live status, view AI/Reception objection reasons, edit & resubmit `OBJECTION_RAISED` applications, and receive mobile push notifications.
  - **`RECEPTION` / `ADMIN` (Reception App):** View & filter incoming cases by source (`USER_APP` vs `RECEPTION`), submit walk-in/phone cases, inspect AI recommendations & traces, approve cases (with optional volunteer assignment), create & manage volunteers, raise manual objections, reject cases, verify volunteer deliveries (`COMPLETED`) or reopen tasks, and view SQL dashboard analytics.
  - **`VOLUNTEER` (Volunteer App / Mode):** Login with Reception-created credentials, receive push alerts on task assignment/reopen, view assigned tasks, mark `IN_PROGRESS`, and submit delivery completion proof (`DELIVERY_SUBMITTED`) for Reception verification.
- **Dual RDBMS Portability:** Runs identically on **PostgreSQL (`asyncpg`)** and **MySQL 8+ (`aiomysql`)** via SQLAlchemy 2.0 Async + Alembic migrations (with in-memory SQLite support for automated tests).
- **Queued Background AI Worker:** Submissions and resubmissions commit immediately (`QUEUED`) and are processed asynchronously by `AIWorker` using `FOR UPDATE SKIP LOCKED` and a 5-agent sequential orchestrator.
- **FCM Push Notifications (No Firestore):** Uses Firebase Cloud Messaging (`firebase-admin` messaging only) with `PUSH_MODE=mock|live` and an in-app notification center.

---

## System & Backend Architecture

```text
┌────────────────────┐     ┌─────────────────────────┐     ┌────────────────────────┐
│     User App       │     │   Reception / Admin App │     │     Volunteer App      │
│    (APPLICANT)     │     │   (RECEPTION / ADMIN)   │     │      (VOLUNTEER)       │
└─────────┬──────────┘     └────────────┬────────────┘     └───────────┬────────────┘
          │                             │                              │
          └─────────────────────────────┼──────────────────────────────┘
                                        │  HTTPS / REST + JWT Bearer
                                        ▼
┌───────────────────────────────────────────────────────────────────────────────────┐
│                         FastAPI Backend (backend/main.py)                         │
│                                                                                   │
│  Modules (backend/src/):                                                          │
│   auth · users · applications · reception · volunteers · dispatches ·             │
│   notifications · dashboard · common (config, JWT, RBAC, jobs) · database         │
└───────────────────┬───────────────────────────────────────┬───────────────────────┘
                    │                                       │
                    ▼                                       ▼
┌───────────────────────────────────────┐   ┌───────────────────────────────────────┐
│  Relational DB (PostgreSQL / MySQL 8) │   │   Background AIWorker (common/jobs)   │
│  10 Tables via SQLAlchemy 2.0 Async   │◄──┤   Claims QUEUED jobs (SKIP LOCKED)    │
│  & Alembic Migrations                 │   │   Runs 5-Agent Sequential Pipeline:   │
└───────────────────┬───────────────────┘   │   Intake → Validation → Severity →    │
                    │                       │   Action → Volunteer Recommendation   │
                    │                       └───────────────────────────────────────┘
                    ▼
┌───────────────────────────────────────┐
│  FCM Push Delivery (notifications)    │
│  Auto-alerts on OBJECTION_RAISED,     │
│  APPROVED, ASSIGNED, REOPEN, COMPLETE │
└───────────────────────────────────────┘
```

---

## Repository & Backend Folder Layout

```text
RaahAI/
├── README.md
├── AGENTS.md
├── pytest.ini
├── .gitignore
├── backend/
│   ├── main.py                                   # FastAPI entrypoint, lifespan (AIWorker start/stop), routers
│   ├── requirements.txt                          # Python dependencies (FastAPI, SQLAlchemy, asyncpg, aiomysql, Alembic, etc.)
│   ├── .env.example                              # Environment template (PostgreSQL / MySQL, Gemini, FCM, JWT)
│   ├── alembic.ini                               # Alembic configuration
│   ├── alembic/
│   │   ├── env.py                                # Async Alembic runner supporting PostgreSQL, MySQL, SQLite
│   │   └── versions/
│   │       ├── ed8cdad5c2a0_initial_rdbms_schema.py
│   │       └── 967d77fedec3_add_volunteer_delivery_verification.py
│   ├── src/
│   │   ├── common/
│   │   │   ├── config.py                         # Pydantic BaseSettings & async DB URL normalization
│   │   │   ├── dependencies.py                   # get_db, get_current_user, require_roles RBAC guard
│   │   │   ├── exceptions.py                     # Domain exceptions & global JSON error handlers
│   │   │   ├── jobs.py                           # AIWorker (asyncio.Event wakeup + DB polling + SKIP LOCKED)
│   │   │   ├── pagination.py                     # Shared pagination metadata & response wrapper
│   │   │   └── security.py                       # PBKDF2-SHA256 password hashing & JWT access/refresh tokens
│   │   ├── database/
│   │   │   ├── base.py                           # DeclarativeBase, UUIDMixin, TimestampMixin
│   │   │   ├── engine.py                         # AsyncEngine & AsyncSessionLocal (Postgres/MySQL pooling)
│   │   │   ├── models_registry.py                # Central ORM model imports for Alembic & metadata
│   │   │   └── types.py                          # Portable Uuid, JSON/JSONB, and non-native Enum types
│   │   ├── auth/                                 # Register, Login (email/phone), Refresh rotation, Logout
│   │   │   ├── model.py                          # RefreshToken
│   │   │   ├── schema.py
│   │   │   ├── service.py
│   │   │   └── router.py
│   │   ├── users/                                # Profile endpoints & Admin staff management
│   │   │   ├── model.py                          # User, UserRole (APPLICANT, VOLUNTEER, RECEPTION, ADMIN)
│   │   │   ├── schema.py
│   │   │   ├── service.py
│   │   │   └── router.py
│   │   ├── applications/                         # User App submission, tracking, and objection resubmission
│   │   │   ├── model.py                          # Application, ApplicationStatusLog, WorkflowStatus, SubmissionSource
│   │   │   ├── schema.py
│   │   │   ├── service.py
│   │   │   └── router.py
│   │   ├── ai_pipeline/                          # Queued AI orchestration & stateless 5-agent pipeline
│   │   │   ├── model.py                          # AIAssessment, AgentTrace, PipelineStatus
│   │   │   ├── schema.py
│   │   │   ├── contracts.py                      # CaseObject, TraceObject & agent enums
│   │   │   ├── gemini_client.py                  # Gemini API wrapper (rate limit, failover, LLM_MODE=mock|live)
│   │   │   ├── orchestrator.py                   # Sequential 5-agent runner + OBJECTION_RAISED auto-notification
│   │   │   └── agents/
│   │   │       ├── intake/                       # Stage 1: Multilingual extraction (Urdu, Roman Urdu, English)
│   │   │       ├── validation/                   # Stage 2: Completeness & fraud signal checks
│   │   │       ├── severity_impact/              # Stage 3: Urgency score (0-10) & time sensitivity
│   │   │       ├── action/                       # Stage 4: Action plan, resource & volunteer profile request
│   │   │       └── dispatch/                     # Stage 5: Best volunteer match & Roman Urdu SMS draft
│   │   ├── volunteers/                           # Volunteer directory CRUD & linked VOLUNTEER login accounts
│   │   │   ├── model.py                          # Volunteer
│   │   │   ├── schema.py
│   │   │   ├── service.py
│   │   │   └── router.py
│   │   ├── dispatches/                           # Dispatch records & Volunteer App task execution endpoints
│   │   │   ├── model.py                          # Dispatch, DispatchRecordStatus (with portable active constraint)
│   │   │   ├── schema.py
│   │   │   ├── service.py
│   │   │   └── router.py                         # /api/v1/volunteer/tasks/*
│   │   ├── reception/                            # Reception queue, approve/assign/objection/reject/verify/reopen
│   │   │   ├── schema.py
│   │   │   ├── service.py
│   │   │   └── router.py                         # /api/v1/reception/applications/*
│   │   ├── notifications/                        # FCM device registration, push sender & in-app alert history
│   │   │   ├── model.py                          # UserDevice, Notification, NotificationEvent, DeliveryStatus
│   │   │   ├── fcm.py                            # FCM multicast sender (PUSH_MODE=mock|live)
│   │   │   ├── schema.py
│   │   │   ├── service.py
│   │   │   └── router.py
│   │   └── dashboard/                            # SQL aggregate analytics for Reception/Admin
│   │       ├── schema.py
│   │       ├── service.py
│   │       └── router.py
│   └── extra/
│       ├── docs/
│       │   ├── RaahAI_Complete_API_and_Flow_Guide.pdf
│       │   ├── RaahAI_Complete_API_and_Flow_Guide.md
│       │   ├── architecture.md
│       │   ├── db_schema.md
│       │   └── api_flows.md
│       ├── postman_collection/
│       │   └── RaahAI_v2_Postman_Collection.json
│       ├── scripts/
│       │   ├── seed_rdbms.py
│       │   ├── check_models.py
│       │   └── gemini_check.py
│       └── tests/
│           └── test_raahai_backend.py
└── frontend/                                     # Flutter client app
```

---

## Core Workflows

### 1. Application & AI Objection Loop
1. Applicant submits via `POST /api/v1/applications` (`USER_APP`) or Reception submits walk-in via `POST /api/v1/reception/applications` (`RECEPTION`).
2. Record is persisted (`workflow_status = SUBMITTED`, `ai_assessments.pipeline_status = QUEUED`) and `AIWorker` wakes up immediately.
3. `AIWorker` runs the 5 agents sequentially inside the job:
   - **Incomplete (`NEED_MORE_INFO` / `INTAKE_FAILED`):** Automatically sets `workflow_status = OBJECTION_RAISED` (`objection_source = AI`), stores `objection_reasons`, and sends an **FCM Push Notification** to the applicant (loop-guarded up to `MAX_AI_RESUBMISSIONS = 3`).
   - **Valid / Flagged:** Moves to `PENDING_REVIEW` with severity score, action plan, and recommended volunteer.
4. On `OBJECTION_RAISED`, the user sees the reasons in `GET /api/v1/applications/my` and edits/resubmits via `PATCH /api/v1/applications/{id}/resubmit` (preserving the same `application_id` and `ticket_id`). The job re-queues and re-evaluates automatically.

### 2. Reception Approval & Volunteer Delivery Verification
1. Reception reviews `PENDING_REVIEW` applications (filterable by `submission_source=USER_APP|RECEPTION`, `severity_level`, `crisis_type`, sorted by `severity | urgency | latest`).
2. Reception can:
   - **Approve without volunteer** (`APPROVED`) → notifies Applicant.
   - **Approve with volunteer** or **Assign/Reassign later** (`ASSIGNED`) → notifies Applicant + Volunteer.
   - **Raise manual objection** (`OBJECTION_RAISED`) or **Reject** (`REJECTED`) → notifies Applicant.
3. Volunteer views assigned tasks (`/api/v1/volunteer/tasks`), marks `IN_PROGRESS` (`/start`), and submits delivery proof (`/submit-completion` → `DELIVERY_SUBMITTED`).
4. Reception verifies delivery (`POST .../complete` → `COMPLETED`, frees volunteer count, notifies Applicant) or reopens (`POST .../reopen-task` → `IN_PROGRESS`, notifies Volunteer).

---

## Database Schema Overview (10 Tables)

| Table | Purpose |
| :--- | :--- |
| `users` | Accounts for `APPLICANT`, `VOLUNTEER`, `RECEPTION`, `ADMIN` |
| `refresh_tokens` | Hashed JWT refresh tokens with revocation tracking |
| `user_devices` | FCM device tokens (`ANDROID`, `IOS`, `WEB`) per user |
| `applications` | Submitted cases, source (`USER_APP` \| `RECEPTION`), extracted fields, workflow & objection state |
| `ai_assessments` | 1:1 AI pipeline state, validation, severity breakdown, action plan, recommended volunteer & SMS draft |
| `agent_traces` | Per-agent execution audit logs tagged by `run_number` |
| `volunteers` | Volunteer directory (`city`, `area`, `skills`, `is_available`, `active_assignments_count`, optional `user_id`) |
| `dispatches` | Volunteer task assignments with `active_application_id` unique constraint (1 active volunteer per case) |
| `application_status_logs` | Full status transition audit timeline |
| `notifications` | FCM push delivery status (`MOCK`, `SENT`, `FAILED`, `NO_DEVICE`) and in-app notification inbox |

---

## Local Setup & Quickstart

### 1. Create Virtual Environment & Install Dependencies
```powershell
python -m venv .venv
.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
```

### 2. Configure Environment (`.env`)
Copy `backend/.env.example` to `.env` in the project root (or `backend/.env`) and set your database and keys:
```env
# PostgreSQL (asyncpg):
DATABASE_URL=postgresql+asyncpg://postgres:postgres@localhost:5432/raahai

# OR MySQL 8+ (aiomysql):
# DATABASE_URL=mysql+aiomysql://root:password@localhost:3306/raahai

JWT_SECRET_KEY=replace-with-a-strong-secret-key
GEMINI_API_KEY=your-gemini-api-key
LLM_MODE=live

# Push Notifications (FCM ONLY — set live when service account JSON is configured)
PUSH_MODE=mock
FCM_CREDENTIALS_PATH=
```

### 3. Run Database Migrations & Seed Demo Accounts
```powershell
.venv\Scripts\python.exe -m alembic -c backend\alembic.ini upgrade head
.venv\Scripts\python.exe backend\extra\scripts\seed_rdbms.py
```

Seeded accounts:
- **Admin:** `admin@raahai.org` / `Admin@123`
- **Reception:** `reception@raahai.org` / `Reception@123`
- **Volunteer:** `tariq.vol@raahai.org` / `Volunteer@123`
- **Applicant:** `+923001112233` (or `ahmed@example.com`) / `User@123`

### 4. Start the API Server
```powershell
.venv\Scripts\python.exe -m uvicorn backend.main:app --reload --port 8000
```
- Swagger UI: `http://localhost:8000/docs`
- Health Check: `http://localhost:8000/health`

### 5. Run Tests
```powershell
.venv\Scripts\python.exe -m pytest -v --tb=short
```

---

## Documentation & Postman Collection

- **Complete Flow & API Reference (PDF):** [RaahAI_Complete_API_and_Flow_Guide.pdf](backend/extra/docs/RaahAI_Complete_API_and_Flow_Guide.pdf)
- **Complete Flow & API Reference (Markdown):** [RaahAI_Complete_API_and_Flow_Guide.md](backend/extra/docs/RaahAI_Complete_API_and_Flow_Guide.md)
- **Postman Collection (v2.1):** [RaahAI_v2_Postman_Collection.json](backend/extra/postman_collection/RaahAI_v2_Postman_Collection.json)
- **DB Schema & API Flows:** [db_schema.md](backend/extra/docs/db_schema.md) · [api_flows.md](backend/extra/docs/api_flows.md) · [architecture.md](backend/extra/docs/architecture.md)
