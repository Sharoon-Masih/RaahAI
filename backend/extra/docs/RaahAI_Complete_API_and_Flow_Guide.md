# RaahAI Backend v2.0 — Complete System Flow & API Reference

**Architecture:** Single-NGO Modular FastAPI (`backend/src/`) · Dual RDBMS (PostgreSQL + MySQL 8+) · Queued 5-Agent AI Worker · FCM Push Notifications  
**Base URL:** `http://localhost:8000` · **API Prefix:** `/api/v1` · **Swagger Docs:** `/docs`

---

## 1. System Overview & User Roles

RaahAI is a single-NGO autonomous case intelligence and relief dispatch platform serving **three client flows** from one unified backend:

| Role | Client Surface | Primary Responsibilities |
| :--- | :--- | :--- |
| **`APPLICANT`** | User App | Register/Login, register FCM device, submit help applications, view own applications & live status, see AI/Reception objection reasons, edit & resubmit `OBJECTION_RAISED` cases, receive push notifications. |
| **`VOLUNTEER`** | Volunteer App / Mode | Login with Reception-created credentials, register FCM device, receive task assignment push notifications, view assigned tasks, mark `IN_PROGRESS`, submit delivery completion (`DELIVERY_SUBMITTED`) with note/proof URL. |
| **`RECEPTION`** | Reception / Admin App | View & filter all applications (`USER_APP` vs `RECEPTION`), enter walk-in/phone applications, inspect AI recommendations & traces, approve cases (with optional volunteer), assign/reassign volunteers, create volunteers & login accounts, raise manual objections, verify volunteer delivery (`COMPLETED`) or reopen (`IN_PROGRESS`), reject cases, view dashboard analytics. |
| **`ADMIN`** | Reception / Admin App | All `RECEPTION` permissions + create `RECEPTION`/`ADMIN` staff accounts (`POST /users/staff`), list & activate/deactivate users. |

---

## 2. End-to-End Application Lifecycle & Flows

### A. User Submission & AI Processing Flow
1. **Submit (`POST /api/v1/applications` or `POST /api/v1/reception/applications`):**
   - Saves row in `applications` (`workflow_status = SUBMITTED`, `submission_source = USER_APP` or `RECEPTION`).
   - Saves row in `ai_assessments` (`pipeline_status = QUEUED`).
   - Deduplicates identical submissions (`dedup_hash`) within a 10-minute window.
   - Wakes up `AIWorker` immediately via `asyncio.Event` (plus periodic DB poll fallback every 5s).
2. **Queued AI Worker (`backend/src/common/jobs.py` → `orchestrator.py`):**
   - Claims next `QUEUED` job safely using `FOR UPDATE SKIP LOCKED` (on PostgreSQL & MySQL 8+).
   - Marks `pipeline_status = RUNNING`, `workflow_status = AI_PROCESSING`.
   - Runs **5 Sequential Agents** inside the job:
     1. **IntakeAgent:** Extracts name, phone, normalized city, crisis type (`food | medical | education | emergency_cash | flood_relief`), family size, monthly income, children/medical flags, language (`urdu | roman_urdu | english | mixed`), and English translation while preserving `description_original`.
     2. **ValidationAgent:** Evaluates completeness & authenticity (`VALID | NEED_MORE_INFO | INVALID`) with humanitarian overrides.
     3. **SeverityImpactAgent:** Computes `severity_score` (0.0–10.0), `severity_level` (`LOW | MEDIUM | HIGH | CRITICAL`), `time_sensitivity` (`IMMEDIATE | TODAY | THIS_WEEK`), `delay_consequence`, and `scoring_breakdown`.
     4. **ActionAgent:** Produces `recommended_action_plan`, `recommended_resource`, and `recommended_volunteer_profile`.
     5. **DispatchAgent (Recommendation Mode):** Matches best available volunteer from SQL DB and drafts a Roman Urdu SMS (`suggested_sms_draft`) **without auto-approving**.
3. **AI Decision Branching:**
   - **Incomplete (`NEED_MORE_INFO` / `INTAKE_FAILED` / missing `crisis_type`):**
     - If `resubmission_count < MAX_AI_RESUBMISSIONS` (default `3`) and objection was not raised by Reception:
       - Marks `workflow_status = OBJECTION_RAISED`, `objection_source = AI`, saves `objection_reasons`.
       - **Auto Push Notification (`OBJECTION_RAISED`)** sent to User App.
     - If `resubmission_count >= 3`:
       - Loop guard routes the case to `PENDING_REVIEW` (or `AI_FAILED` if intake crashed) for Reception human handling.
   - **Complete (`VALID` or flagged `INVALID`):**
     - Marks `workflow_status = PENDING_REVIEW` with AI score, plan, and recommended volunteer ready for Reception.

### B. Resubmission Flow (User Fixes Objection)
1. User views **My Applications** (`GET /api/v1/applications/my`) and sees `workflow_status = OBJECTION_RAISED` with exact `objection_reasons`.
2. User calls `PATCH /api/v1/applications/{id}/resubmit` with updated fields and/or `clarification_note`.
3. Backend preserves the **same `application_id` and `ticket_id`**, increments `resubmission_count`, merges updates into `raw_input`, sets `workflow_status = AI_PROCESSING` and `ai_assessments.pipeline_status = QUEUED`, and wakes `AIWorker`.
4. `AIWorker` re-runs the full 5-agent orchestrator (bypassing dedup check), updates `ai_assessments`, and appends new `agent_traces` under `run_number = resubmission_count + 1`.

### C. Reception Review, Volunteer Delivery & Verification Flow (Option 3)
1. **Review Queue:** Reception lists cases via `GET /api/v1/reception/applications` filtered by `submission_source=USER_APP|RECEPTION`, `workflow_status`, `severity_level`, `crisis_type`, sorted by `severity | urgency | latest`.
2. **Decision Actions:**
   - **Approve without Volunteer (`POST .../approve` with `volunteer_id=null`):** `workflow_status = APPROVED` → Push `APPLICATION_APPROVED` to Applicant.
   - **Approve with Volunteer (`POST .../approve` with `volunteer_id`):** `workflow_status = ASSIGNED`, creates `Dispatch` row → Push `VOLUNTEER_ASSIGNED` to Applicant + Push `TASK_ASSIGNED_TO_VOLUNTEER` to Volunteer.
   - **Assign / Reassign Later (`POST .../assign-volunteer`):** Closes prior active dispatch as `REASSIGNED`, assigns new volunteer → Push notifications to Applicant & Volunteer.
   - **Manual Objection (`POST .../raise-objection`):** `workflow_status = OBJECTION_RAISED` (`objection_source = RECEPTION`) → Push `OBJECTION_RAISED` to Applicant.
   - **Reject (`POST .../reject`):** `workflow_status = REJECTED`, frees active dispatch if any → Push `APPLICATION_REJECTED` to Applicant.
3. **Volunteer Execution & Reception Verification:**
   - Volunteer logs in (`role = VOLUNTEER`), views `GET /api/v1/volunteer/tasks`.
   - Volunteer starts task (`POST .../start`) → `IN_PROGRESS`.
   - Volunteer delivers aid & submits proof (`POST .../submit-completion` with `delivery_note`, `proof_url`) → **`DELIVERY_SUBMITTED`**.
   - **Reception verifies delivery:**
     - **Verified (`POST .../complete`):** Marks `workflow_status = COMPLETED`, frees volunteer (`active_assignments_count -= 1`) → Push `CASE_COMPLETED` to Applicant.
     - **Issue found (`POST .../reopen-task`):** Reopens to `IN_PROGRESS` with reason → Push `TASK_REOPENED_FOR_VOLUNTEER` to Volunteer.

---

## 3. Workflow Statuses & Automatic Push Notifications

| `workflow_status` | Set By | Push Event Sent | Recipient |
| :--- | :--- | :--- | :--- |
| `SUBMITTED` | Applicant / Reception | — | — |
| `AI_PROCESSING` | AIWorker / Resubmit | — | — |
| `OBJECTION_RAISED` | AI or Reception | `OBJECTION_RAISED` | Applicant |
| `PENDING_REVIEW` | AIWorker | — | — |
| `APPROVED` | Reception / Admin | `APPLICATION_APPROVED` | Applicant |
| `ASSIGNED` | Reception / Admin | `VOLUNTEER_ASSIGNED` / `TASK_ASSIGNED_TO_VOLUNTEER` | Applicant + Volunteer |
| `IN_PROGRESS` | Volunteer (`start`) / Reception (`reopen-task`) | `TASK_REOPENED_FOR_VOLUNTEER` *(on reopen)* | Volunteer |
| `DELIVERY_SUBMITTED` | Volunteer (`submit-completion`) | — | — |
| `COMPLETED` | Reception / Admin (`complete`) | `CASE_COMPLETED` | Applicant |
| `REJECTED` | Reception / Admin (`reject`) | `APPLICATION_REJECTED` | Applicant |
| `AI_FAILED` | AIWorker | — | — |

---

## 4. Relational Database Schema (10 Tables)

1. `users` (`id`, `full_name`, `email`, `phone`, `password_hash`, `role`, `city`, `is_active`)
2. `refresh_tokens` (`id`, `user_id` FK, `token_hash`, `expires_at`, `revoked_at`)
3. `user_devices` (`id`, `user_id` FK, `fcm_token`, `platform`, `device_name`, `is_active`, `last_seen_at`)
4. `applications` (`id`, `ticket_id`, `applicant_user_id` FK nullable, `submitted_by_user_id` FK, `submission_source`, `raw_input`, `dedup_hash`, extracted fields, `workflow_status`, `objection_source`, `objection_reasons`, `resubmission_count`, `reviewed_by_id` FK, `admin_notes`, `rejection_reason`)
5. `ai_assessments` (1:1 `application_id` FK, `pipeline_status`, `pipeline_stage`, validation fields, severity fields, `recommended_action_plan`, `recommended_resource`, `recommended_volunteer_id` FK, `suggested_sms_draft`, diagnostics)
6. `agent_traces` (`application_id` FK, `run_number`, `agent_name`, `action`, `reasoning`, `tool_calls`, `output_summary`)
7. `volunteers` (`id`, `user_id` FK nullable, `full_name`, `phone`, `email`, `city`, `area`, `skills`, `is_available`, `active_assignments_count`, `created_by_id` FK)
8. `dispatches` (`application_id` FK, `active_application_id` UNIQUE nullable, `volunteer_id` FK, `assigned_by_id` FK, `status`, `volunteer_instruction`, `sms_sent_text`, `assigned_at`, `started_at`, `delivery_submitted_at`, `delivery_note`, `proof_url`, `verification_note`, `completed_at`)
9. `application_status_logs` (`application_id` FK, `from_status`, `to_status`, `changed_by_id` FK, `note`, `created_at`)
10. `notifications` (`user_id` FK, `application_id` FK, `event_type`, `title`, `body`, `data`, `delivery_status`, `fcm_message_id`, `error_message`, `is_read`)

---

## 5. Complete API Endpoint Reference

### 5.1 Health
| Method | Path | Auth | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/` | Public | Service metadata, DB dialect, pipeline summary |
| `GET` | `/health` | Public | Live RDBMS `SELECT 1` probe + LLM/Push modes |

### 5.2 Authentication (`/api/v1/auth`)
| Method | Path | Auth | Request Body / Params | Response |
| :--- | :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | Public | `{ full_name, email?, phone?, password, city? }` *(email or phone required)* | `201` `{ access_token, refresh_token, token_type, expires_in_minutes, user }` |
| `POST` | `/api/v1/auth/login` | Public | `{ identifier (email or phone), password }` | `200` `TokenResponse` |
| `POST` | `/api/v1/auth/refresh` | Public | `{ refresh_token }` | `200` Rotated `TokenResponse` |
| `POST` | `/api/v1/auth/logout` | Any Authenticated | `{ refresh_token?, fcm_token? }` | `200` `{ success, message }` |

### 5.3 Users & Staff (`/api/v1/users`)
| Method | Path | Auth | Request Body / Params | Response |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/users/me` | Any Authenticated | — | `UserResponse` |
| `PATCH` | `/api/v1/users/me` | Any Authenticated | `{ full_name?, city?, phone?, email? }` | Updated `UserResponse` |
| `POST` | `/api/v1/users/staff` | `ADMIN` | `{ full_name, email?, phone?, password, role: "RECEPTION" \| "ADMIN", city? }` | `201` `UserResponse` |
| `GET` | `/api/v1/users` | `ADMIN` | Query: `role?`, `page`, `limit` | `PaginatedResponse<UserResponse>` |
| `PATCH` | `/api/v1/users/{user_id}/status` | `ADMIN` | `{ is_active: bool }` | Updated `UserResponse` |

### 5.4 User Applications (`/api/v1/applications`)
| Method | Path | Auth | Request Body / Params | Response |
| :--- | :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/applications` | Any Authenticated (`USER_APP`) | `{ raw_input?, applicant_name?, phone?, location_text?, crisis_type?, family_size?, income_monthly?, description? }` | `201` `{ success, message, application_id, ticket_id, workflow_status, is_duplicate }` |
| `GET` | `/api/v1/applications/my` | Any Authenticated | Query: `workflow_status?`, `crisis_type?`, `page`, `limit` | `PaginatedResponse<ApplicationSummaryResponse>` |
| `GET` | `/api/v1/applications/{application_id}` | Owner (`applicant_user_id`) | — | `ApplicationDetailResponse` *(without internal AI traces)* |
| `PATCH` | `/api/v1/applications/{application_id}/resubmit` | Owner (`OBJECTION_RAISED` only) | `{ raw_input?, applicant_name?, phone?, location_text?, crisis_type?, family_size?, income_monthly?, description?, clarification_note? }` | `200` `SubmitApplicationResponse` (`AI_PROCESSING`) |

### 5.5 Reception & Admin Review (`/api/v1/reception/applications`)
All routes require `RECEPTION` or `ADMIN` role.

| Method | Path | Request Body / Query Params | Purpose |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/reception/applications` | Query: `submission_source?` (`USER_APP\|RECEPTION`), `workflow_status?`, `severity_level?`, `crisis_type?`, `location?`, `search?`, `sort_by=latest\|severity\|urgency`, `page`, `limit` | Paginated reception queue |
| `POST` | `/api/v1/reception/applications` | Same as `SubmitApplicationRequest` | Enter walk-in / phone application (`submission_source=RECEPTION`) |
| `GET` | `/api/v1/reception/applications/{application_id}` | — | Full detail including `ai_assessment`, `active_dispatch`, `status_logs`, and `agent_traces` |
| `PATCH` | `/api/v1/reception/applications/{application_id}/resubmit` | Same as `ResubmitApplicationRequest` | Edit & resubmit `OBJECTION_RAISED` case |
| `POST` | `/api/v1/reception/applications/{application_id}/approve` | `{ admin_notes?, volunteer_id?, volunteer_instruction?, sms_text? }` | Approve (`APPROVED` or `ASSIGNED` if `volunteer_id` provided) + Push |
| `POST` | `/api/v1/reception/applications/{application_id}/assign-volunteer` | `{ volunteer_id, volunteer_instruction?, sms_text? }` | Assign or reassign volunteer + Push to Applicant & Volunteer |
| `POST` | `/api/v1/reception/applications/{application_id}/raise-objection` | `{ reasons: string[], admin_notes? }` | Set `OBJECTION_RAISED` (`RECEPTION`) + Push to Applicant |
| `POST` | `/api/v1/reception/applications/{application_id}/reject` | `{ reason, admin_notes? }` | Reject case, release active dispatch + Push to Applicant |
| `POST` | `/api/v1/reception/applications/{application_id}/complete` | `{ completion_note? }` | Verify delivery (`DELIVERY_SUBMITTED`/`APPROVED`/`ASSIGNED`/`IN_PROGRESS`) → `COMPLETED` + Push |
| `POST` | `/api/v1/reception/applications/{application_id}/reopen-task` | `{ reason }` | Reopen `DELIVERY_SUBMITTED` back to `IN_PROGRESS` + Push to Volunteer |
| `POST` | `/api/v1/reception/applications/{application_id}/requeue-ai` | — | Re-queue failed/stale application for AI processing |

### 5.6 Volunteers Management (`/api/v1/volunteers`)
All routes require `RECEPTION` or `ADMIN` role.

| Method | Path | Request Body / Query Params | Purpose |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/volunteers` | `{ full_name, phone, email?, city, area?, skills?, is_available?, password? }` | Create volunteer (and optional `VOLUNTEER` login if `password` provided) |
| `GET` | `/api/v1/volunteers` | Query: `city?`, `available?`, `search?`, `page`, `limit` | List volunteers sorted by availability & load |
| `GET` | `/api/v1/volunteers/{volunteer_id}` | — | Get volunteer details |
| `POST` | `/api/v1/volunteers/{volunteer_id}/account` | `{ password }` | Create `VOLUNTEER` login account for existing volunteer |
| `PATCH` | `/api/v1/volunteers/{volunteer_id}` | `{ full_name?, phone?, email?, city?, area?, skills?, is_available? }` | Update profile or toggle availability |
| `DELETE` | `/api/v1/volunteers/{volunteer_id}` | — | Mark unavailable (blocked if `active_assignments_count > 0`) |

### 5.7 Volunteer App Tasks (`/api/v1/volunteer/tasks`)
All routes require `VOLUNTEER` role.

| Method | Path | Request Body / Query Params | Purpose |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/volunteer/tasks` | Query: `status?` (`ASSIGNED\|IN_PROGRESS\|DELIVERY_SUBMITTED\|COMPLETED`), `page`, `limit` | List tasks assigned to current volunteer |
| `GET` | `/api/v1/volunteer/tasks/{dispatch_id}` | — | View task details, location, action plan & instructions |
| `POST` | `/api/v1/volunteer/tasks/{dispatch_id}/start` | — | Start delivery (`ASSIGNED` → `IN_PROGRESS`) |
| `POST` | `/api/v1/volunteer/tasks/{dispatch_id}/submit-completion` | `{ delivery_note, proof_url? }` | Mark `DELIVERY_SUBMITTED` for Reception verification |

### 5.8 Notifications & FCM Devices (`/api/v1/notifications`)
All routes require any authenticated user (`APPLICANT`, `VOLUNTEER`, `RECEPTION`, `ADMIN`).

| Method | Path | Request Body / Query Params | Purpose |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/notifications/devices` | `{ fcm_token, platform: "ANDROID"\|"IOS"\|"WEB", device_name? }` | Register or reassign FCM token to current user |
| `DELETE` | `/api/v1/notifications/devices` | Query: `fcm_token` | Deactivate device token |
| `GET` | `/api/v1/notifications` | Query: `unread_only=false`, `page`, `limit` | List notifications + `unread_count` |
| `PATCH` | `/api/v1/notifications/{notification_id}/read` | — | Mark single notification read |
| `POST` | `/api/v1/notifications/read-all` | — | Mark all notifications read |

### 5.9 Dashboard (`/api/v1/dashboard`)
| Method | Path | Auth | Purpose |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/dashboard/summary` | `RECEPTION` \| `ADMIN` | SQL aggregate overview (`total_applications`, `by_status`, `by_source`, `severity_breakdown`, `crisis_breakdown`, `volunteer_metrics`, `recent_critical_cases`) |

---

## 6. Local Setup, Database & Keys Configuration

1. **Copy environment template:** `backend/.env.example` → `.env`
2. **Choose RDBMS in `.env`:**
   - PostgreSQL: `DATABASE_URL=postgresql+asyncpg://postgres:postgres@localhost:5432/raahai`
   - MySQL 8+: `DATABASE_URL=mysql+aiomysql://root:password@localhost:3306/raahai`
3. **Configure AI & Push Keys in `.env`:**
   - Gemini: `GEMINI_API_KEY=...` and `LLM_MODE=live` (or `mock` for offline dev)
   - Push (FCM ONLY): `PUSH_MODE=live` and `FCM_CREDENTIALS_PATH=path/to/firebase-service-account.json` (or `mock` for offline dev)
4. **Run Migrations, Seed & Server:**
   ```powershell
   .venv\Scripts\python.exe -m alembic -c backend\alembic.ini upgrade head
   .venv\Scripts\python.exe backend\extra\scripts\seed_rdbms.py
   .venv\Scripts\python.exe -m uvicorn backend.main:app --reload --port 8000
   ```
5. **Default Seed Accounts (`scripts/seed_rdbms.py`):**
   - Admin: `admin@raahai.org` / `Admin@123`
   - Reception: `reception@raahai.org` / `Reception@123`
   - Volunteer: `tariq.vol@raahai.org` / `Volunteer@123`
   - Applicant: `+923001112233` (or `ahmed@example.com`) / `User@123`
