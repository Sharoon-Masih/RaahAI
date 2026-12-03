# RaahAI v2.0 API Contract & Specification

**Date**: 2 Dec 2026  
**Document**: `docs/01_api_contract.md`  
**Base URL**: `http://localhost:8000` (Android emulator: `http://10.0.2.2:8000`)  
**Prefix**: `/api/v1`  
**Auth Header**: `Authorization: Bearer <access_token>`  
**Swagger / OpenAPI Docs**: `/docs`

---

## 1. Authentication & Seed Credentials

### Seed Accounts (Development)
| Role | Email / Identifier | Password | Description |
|---|---|---|---|
| **ADMIN** | `admin@raahai.org` | `Admin@123` | Full system access, staff management, user activation |
| **RECEPTION** | `reception@raahai.org` | `Reception@123` | Queue review, walk-in intake, approve, assign, objections |
| **VOLUNTEER** | `tariq.vol@raahai.org` | `Volunteer@123` | Task execution, start task, submit proof/completion |
| **APPLICANT** | `+923001112233` (or `ahmed@example.com`) | `User@123` | Self-registered citizen, case submission, resubmission |

---

## 2. Core Enums & Data Types

### Roles (`UserRole`)
* `ADMIN`
* `RECEPTION`
* `VOLUNTEER`
* `APPLICANT`

### Workflow Statuses (`WorkflowStatus`)
1. `SUBMITTED` — Just created by user or reception; awaiting AI worker claim.
2. `AI_PROCESSING` — Claimed by `AIWorker`; 5-agent pipeline running.
3. `OBJECTION_RAISED` — AI or Reception detected missing data / issue; requires applicant resubmission.
4. `PENDING_REVIEW` — Pipeline complete; ready for Reception review & action.
5. `APPROVED` — Approved by Reception without immediate volunteer assignment.
6. `ASSIGNED` — Volunteer assigned to case; dispatch active.
7. `IN_PROGRESS` — Volunteer started delivery.
8. `DELIVERY_SUBMITTED` — Volunteer completed delivery and uploaded note + proof URL; awaiting Reception verification.
9. `COMPLETED` — Reception verified delivery and closed case.
10. `REJECTED` — Application rejected by Reception with reason.
11. `AI_FAILED` — AI pipeline crashed or exceeded retry limit.

### Objection Source (`ObjectionSource`)
* `AI`
* `RECEPTION`

### Submission Source (`SubmissionSource`)
* `USER_APP`
* `RECEPTION`

### Crisis Types (`CrisisType`)
* `food` — Food Assistance
* `medical` — Medical Emergency
* `education` — Education Support
* `emergency_cash` — Emergency Cash
* `flood_relief` — Flood Relief

### Device Platforms (`DevicePlatform`)
* `ANDROID`
* `IOS`
* `WEB`

### Severity Levels (`SeverityLevel`)
* `LOW` (#16A34A)
* `MEDIUM` (#F59E0B)
* `HIGH` (#EA580C)
* `CRITICAL` (#DC2626)

---

## 3. Phone Number Normalization
* Function: `normalize_phone(raw: str)`
* Strips all whitespace, hyphens, and parentheses: `raw.replace(" ", "").replace("-", "").replace("(", "").replace(")", "")`.
* Both `+923001234567` and `03001234567` are valid input representations.
* When login identifier is submitted, it is looked up against `email` OR `phone` (with stripped digits).

---

## 4. Shared Envelopes & Response Shapes

### 4.1 Pagination Envelope (`PaginatedResponse<T>`)
```json
{
  "pagination": {
    "page": 1,
    "limit": 20,
    "total_records": 42,
    "total_pages": 3,
    "has_next": true,
    "has_prev": false
  },
  "data": [
    { ... }
  ]
}
```

### 4.2 Error Response Envelope
Domain AppError format:
```json
{
  "success": false,
  "error": "BAD_REQUEST | NOT_FOUND | FORBIDDEN | CONFLICT | UNAUTHORIZED | HTTP_ERROR | INTERNAL_SERVER_ERROR",
  "detail": "Descriptive message or validation failure details."
}
```
Validation error (HTTP 422 Unprocessable Entity):
FastAPI standard validation format containing `detail: [{"loc": ["body", "field"], "msg": "...", "type": "..."}]`.

---

## 5. Push Notification Payload Keys

When the backend triggers FCM via `notify_application_event`:
* `title`: String header (e.g. `Objection Raised: RA-20261202-001`)
* `body`: String explanation
* `data`: Key-value string map:
  * `application_id`: UUID string
  * `ticket_id`: Human-readable ticket ID string (e.g. `RA-20261202-001`)
  * `event_type`: One of:
    * `OBJECTION_RAISED`
    * `APPLICATION_APPROVED`
    * `APPLICATION_REJECTED`
    * `VOLUNTEER_ASSIGNED`
    * `TASK_ASSIGNED_TO_VOLUNTEER`
    * `TASK_REOPENED_FOR_VOLUNTEER`
    * `CASE_COMPLETED`
  * Plus extra string fields:
    * `workflow_status`: Target status (e.g. `IN_PROGRESS`, `OBJECTION_RAISED`)
    * `dispatch_id`: UUID string (present on volunteer task notifications)

---

## 6. Real Status Transition Matrix

Validated directly against backend services (`backend/src/reception/service.py` & `dispatches/service.py`):

| Current Status | Allowed Action Endpoint | Resulting Status | Notes / Role |
|---|---|---|---|
| `SUBMITTED` | AI Worker claims | `AI_PROCESSING` | Automated |
| `AI_PROCESSING` | AI Pipeline finishes | `PENDING_REVIEW` or `OBJECTION_RAISED` or `AI_FAILED` | Automated |
| `OBJECTION_RAISED` | `PATCH /applications/{id}/resubmit` | `AI_PROCESSING` | Applicant or Reception |
| `OBJECTION_RAISED` | `POST .../reject` | `REJECTED` | Reception |
| `PENDING_REVIEW` | `POST .../approve` (no volunteer) | `APPROVED` | Reception |
| `PENDING_REVIEW` | `POST .../approve` (with volunteer) | `ASSIGNED` | Reception |
| `PENDING_REVIEW` | `POST .../assign-volunteer` | `ASSIGNED` | Reception |
| `PENDING_REVIEW` | `POST .../raise-objection` | `OBJECTION_RAISED` | Reception |
| `PENDING_REVIEW` | `POST .../reject` | `REJECTED` | Reception |
| `PENDING_REVIEW` | `POST .../requeue-ai` | `AI_PROCESSING` | Reception |
| `APPROVED` | `POST .../assign-volunteer` | `ASSIGNED` | Reception |
| `APPROVED` | `POST .../reject` | `REJECTED` | Reception |
| `APPROVED` | `POST .../complete` | `COMPLETED` | Direct completion |
| `ASSIGNED` | `POST .../assign-volunteer` (reassign) | `ASSIGNED` | Closes previous dispatch |
| `ASSIGNED` | `POST /volunteer/tasks/{id}/start` | `IN_PROGRESS` | Volunteer only |
| `ASSIGNED` | `POST .../reject` | `REJECTED` | Reception |
| `IN_PROGRESS` | `POST /volunteer/tasks/{id}/submit-completion` | `DELIVERY_SUBMITTED` | Volunteer only |
| `DELIVERY_SUBMITTED` | `POST .../complete` | `COMPLETED` | Reception verification |
| `DELIVERY_SUBMITTED` | `POST .../reopen-task` | `IN_PROGRESS` | Reception requests fix |
| `AI_FAILED` | `POST .../requeue-ai` | `AI_PROCESSING` | Reception re-runs AI |
| `COMPLETED` | *(Terminal)* | — | Immutable closed state |
| `REJECTED` | *(Terminal)* | — | Immutable closed state |
