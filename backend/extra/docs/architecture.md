# RaahAI Backend Architecture (v2.0 — Modular RDBMS)

## Overview
RaahAI is a single-NGO humanitarian case intelligence and dispatch system with two client surfaces:
1. **User App (`APPLICANT` role):** Submit help requests, track live status & objections, edit/resubmit `OBJECTION_RAISED` applications, and receive mobile push notifications.
2. **Reception / Admin App (`RECEPTION` / `ADMIN` roles):** Review incoming cases (`USER_APP` vs `RECEPTION` source filtering), inspect AI recommendations, approve cases (with optional volunteer assignment), create/manage volunteers, raise manual objections, reject/complete cases, and view SQL dashboard analytics.

## Directory Layout
```text
backend/
├── main.py                  # FastAPI entrypoint, lifespan (AIWorker start/stop), routers
├── requirements.txt
├── alembic.ini & alembic/   # Async migrations (PostgreSQL & MySQL 8+)
├── src/
│   ├── common/              # config, security (JWT/PBKDF2), dependencies, exceptions, pagination, jobs (AIWorker)
│   ├── database/            # SQLAlchemy 2.0 async engine, Base, portable UUID/JSON/Enum types
│   ├── auth/                # Register, Login (email/phone), Refresh rotation, Logout
│   ├── users/               # User profiles & Admin staff management
│   ├── applications/        # User submission, My Applications, Resubmit after objection
│   ├── ai_pipeline/         # AIAssessment, AgentTrace, Gemini client, 5-agent Orchestrator & agents/
│   ├── volunteers/          # Volunteer directory CRUD & availability
│   ├── dispatches/          # Dispatch assignments & reassignment history
│   ├── reception/           # Reception queue, approve/reject/assign/objection/complete
│   ├── notifications/       # FCM push delivery (PUSH_MODE=mock|live) + in-app notification log
│   └── dashboard/           # SQL aggregate statistics
└── tests/                   # Pytest suite (async SQLite + LLM/FCM mocks)
```

## Background AI Job Worker (`src/common/jobs.py`)
- Submissions and resubmissions write `ai_assessments.pipeline_status = QUEUED` and return immediately.
- `AIWorker` runs via instant `asyncio.Event` wakeup + periodic DB polling fallback, claiming queued jobs with `FOR UPDATE SKIP LOCKED` (on PostgreSQL and MySQL 8+).
- Inside the worker job, `run_orchestrator_for_application` runs the 5 sequential agents (`Intake → Validation → SeverityImpact → Action → DispatchRecommendation`) without auto-dispatching.
- Incomplete applications (`NEED_MORE_INFO` / `INTAKE_FAILED`) automatically transition to `OBJECTION_RAISED` (up to `MAX_AI_RESUBMISSIONS`, default 3) and send an FCM push notification to the applicant.
