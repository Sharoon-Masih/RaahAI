# RaahAI Backend Request List (Frontend v2 → Backend Integration)

**Date**: 3 December 2026  
**Document**: `docs/backend_requests.md`  
**Authors**: RaahAI Frontend Team  
**Audience**: Backend Development Team (FastAPI / Database / AI Pipeline)  
**Status**: Formal Integration Specification (Phase 7, Task T7.2)

---

## Executive Summary
This document compiles the formal backend requests, contract specifications, and schema alignments required to ensure seamless production interoperability between the **RaahAI Frontend v2** (Flutter multi-role Web, Android, iOS) and the **RaahAI FastAPI Backend v2**.

All 10 items have been audited against the existing backend implementation in `backend/src/` to provide exact file references, line numbers, and copy-pasteable schemas.

---

## 1. Full Response Schemas & Field Naming Alignment

### 1.1 Field Naming Discrepancies
| Context | Current Backend Field (`backend/src/applications/schema.py`) | Legacy / AGENTS.md Field | Frontend v2 Expectation | Recommendation |
|---|---|---|---|---|
| Assigned Volunteer | `assigned_volunteer_name` (`str \| None`) | `volunteer_assigned` | `assigned_volunteer_name` | Maintain `assigned_volunteer_name` in `ApplicationSummaryResponse` & `ApplicationDetailResponse`. If legacy clients read `volunteer_assigned`, add a Pydantic `@computed_field` alias. |
| Ticket ID | `ticket_id` (e.g. `TKT-20261202-0001`) | `ticket_id` | `ticket_id` | Keep uniform across all endpoints. Ensure it is indexed and non-null. |
| Dispatch ID | Nested in `active_dispatch.id` | N/A | `active_dispatch.id` or `dispatch_id` | Keep `active_dispatch: Optional[DispatchResponse]` in `ApplicationDetailResponse`. In Push payloads, supply top-level `dispatch_id`. |
| Pipeline Status | `ai_assessment.pipeline_status` | `pipeline_stage` | `pipeline_status` & `pipeline_stage` | Both fields are currently returned in `AIAssessmentResponse` — keep both for granular UI timeline rendering. |

### 1.2 `ApplicationDetailResponse` Schema Contract
Frontend consumes the full tree below on `/reception/applications/:id` and `/applicant/applications/:id`:
```json
{
  "id": "uuid",
  "ticket_id": "TKT-20261203-0042",
  "submission_source": "USER_APP | RECEPTION",
  "workflow_status": "SUBMITTED | AI_PROCESSING | OBJECTION_RAISED | PENDING_REVIEW | APPROVED | ASSIGNED | IN_PROGRESS | DELIVERY_SUBMITTED | COMPLETED | REJECTED | AI_FAILED",
  "applicant_name": "string | null",
  "phone": "string | null",
  "location_raw": "string | null",
  "location_normalized": "string | null",
  "crisis_type": "food | medical | education | emergency_cash | flood_relief | shelter | other",
  "family_size": 4,
  "income_monthly": 15000,
  "has_children": true,
  "medical_emergency": false,
  "language_detected": "urdu | roman_urdu | english | mixed",
  "description_original": "string",
  "description_en": "string",
  "objection_source": "AI | RECEPTION | null",
  "objection_reasons": ["string"],
  "objection_raised_at": "ISO-8601 | null",
  "resubmission_count": 0,
  "last_resubmitted_at": "ISO-8601 | null",
  "reviewed_by_id": "uuid | null",
  "reviewed_at": "ISO-8601 | null",
  "admin_notes": "string | null",
  "rejection_reason": "string | null",
  "assigned_volunteer_name": "string | null",
  "created_at": "ISO-8601",
  "updated_at": "ISO-8601",
  "ai_assessment": {
    "severity_score": 7.5,
    "severity_level": "LOW | MEDIUM | HIGH | CRITICAL",
    "time_sensitivity": "IMMEDIATE | TODAY | THIS_WEEK",
    "impact_time_hours": 12,
    "recommended_action": "string",
    "pipeline_status": "QUEUED | PROCESSING | COMPLETED | FAILED | BYPASS",
    "pipeline_stage": "string",
    "completed_at": "ISO-8601 | null"
  },
  "active_dispatch": {
    "id": "uuid",
    "application_id": "uuid",
    "volunteer_id": "uuid",
    "volunteer_name": "string",
    "volunteer_phone": "string",
    "status": "ASSIGNED | IN_PROGRESS | DELIVERY_SUBMITTED | COMPLETED | REOPENED | REASSIGNED | CANCELLED",
    "volunteer_instruction": "string",
    "completion_note": "string | null",
    "proof_url": "string | null",
    "verification_note": "string | null",
    "assigned_at": "ISO-8601",
    "started_at": "ISO-8601 | null",
    "submitted_at": "ISO-8601 | null",
    "completed_at": "ISO-8601 | null"
  },
  "status_logs": [
    {
      "id": "uuid",
      "from_status": "string | null",
      "to_status": "string",
      "changed_by_id": "uuid | null",
      "note": "string | null",
      "created_at": "ISO-8601"
    }
  ],
  "agent_traces": [
    {
      "id": "uuid",
      "agent_name": "IntakeAgent | ValidationAgent | SeverityImpactAgent | ActionAgent | DispatchAgent",
      "stage_order": 1,
      "status": "SUCCESS | FAILED | SKIPPED",
      "execution_time_ms": 420,
      "reasoning": "string | null",
      "tool_calls": [],
      "output_summary": "string | null",
      "created_at": "ISO-8601"
    }
  ]
}
```

---

## 2. Allowed Status Transitions & State Machine

### 2.1 Complete Lifecycle State Machine
```mermaid
stateDiagram-v2
    [*] --> SUBMITTED : User App / Walk-in
    SUBMITTED --> AI_PROCESSING : AIWorker picks up
    
    AI_PROCESSING --> PENDING_REVIEW : AI Validated
    AI_PROCESSING --> OBJECTION_RAISED : AI Flags Missing Info / Fraud
    AI_PROCESSING --> AI_FAILED : Gemini Error / Timeout
    
    AI_FAILED --> AI_PROCESSING : Reception Re-queue
    AI_FAILED --> PENDING_REVIEW : Reception Manual Triage
    
    OBJECTION_RAISED --> AI_PROCESSING : Applicant Resubmits
    OBJECTION_RAISED --> REJECTED : Reception Rejects
    
    PENDING_REVIEW --> APPROVED : Reception Approves (no volunteer)
    PENDING_REVIEW --> ASSIGNED : Reception Approves + Assigns Volunteer
    PENDING_REVIEW --> OBJECTION_RAISED : Reception Raises Objection
    PENDING_REVIEW --> REJECTED : Reception Rejects
    
    APPROVED --> ASSIGNED : Volunteer Assigned Later
    APPROVED --> COMPLETED : Direct Walk-in Fulfillment
    
    ASSIGNED --> IN_PROGRESS : Volunteer taps "Start Task"
    ASSIGNED --> ASSIGNED : Reception Reassigns Volunteer
    
    IN_PROGRESS --> DELIVERY_SUBMITTED : Volunteer Submits Proof
    
    DELIVERY_SUBMITTED --> COMPLETED : Reception Verifies Delivery
    DELIVERY_SUBMITTED --> IN_PROGRESS : Reception Reopens (Requires Revision)
    
    COMPLETED --> [*] : Final State
    REJECTED --> [*] : Final State
```

### 2.2 Status Transition Rules Matrix
| Current Status | Allowed Target Statuses | Initiating Role | Endpoint / Trigger |
|---|---|---|---|
| `SUBMITTED` | `AI_PROCESSING` | System (AI Worker) | Automatic queue worker |
| `AI_PROCESSING` | `PENDING_REVIEW`, `OBJECTION_RAISED`, `AI_FAILED` | System (AI Pipeline) | Pipeline outcome |
| `AI_FAILED` | `AI_PROCESSING`, `PENDING_REVIEW` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/requeue-ai` |
| `OBJECTION_RAISED` | `AI_PROCESSING` | `APPLICANT` | `POST /applications/{id}/resubmit` |
| `OBJECTION_RAISED` | `REJECTED` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/reject` |
| `PENDING_REVIEW` | `APPROVED`, `ASSIGNED` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/approve` |
| `PENDING_REVIEW` | `OBJECTION_RAISED` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/raise-objection` |
| `PENDING_REVIEW` | `REJECTED` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/reject` |
| `APPROVED` | `ASSIGNED` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/assign-volunteer` |
| `APPROVED` | `COMPLETED` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/complete` |
| `ASSIGNED` | `IN_PROGRESS` | `VOLUNTEER` | `POST /volunteer/tasks/{dispatch_id}/start` |
| `ASSIGNED` | `ASSIGNED` (Reassign) | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/assign-volunteer` |
| `IN_PROGRESS` | `DELIVERY_SUBMITTED` | `VOLUNTEER` | `POST /volunteer/tasks/{dispatch_id}/submit-completion` |
| `DELIVERY_SUBMITTED` | `COMPLETED` | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/complete` |
| `DELIVERY_SUBMITTED` | `IN_PROGRESS` (Reopened) | `RECEPTION`, `ADMIN` | `POST /reception/applications/{id}/reopen` |
| `COMPLETED` | *None* | N/A | Terminal state — cannot reopen or edit |
| `REJECTED` | *None* | N/A | Terminal state — cannot reopen or edit |

---

## 3. Push Data Payload Keys (FCM Push & In-App Alerts)

### 3.1 Problem Identified in Backend
In `backend/src/reception/service.py` (lines 255-264 and 567-572):
```python
await notification_service.notify_application_event(
    db,
    user_id=vol.user_id,
    application_id=app.id,
    ticket_id=app.ticket_id,
    event_type=NotificationEvent.TASK_ASSIGNED_TO_VOLUNTEER, # or TASK_REOPENED_FOR_VOLUNTEER
    # Missing dispatch_id in extra_data!
)
```
Because `dispatch_id` was omitted, mobile clients receiving background/terminated pushes had to perform an extra REST round-trip to map `application_id` → `dispatch_id`.

### 3.2 Required Change
Pass `extra_data={"dispatch_id": str(dispatch.id)}` whenever dispatch events occur.

### 3.3 Exact Data Payload Schema for Each Event
| Event (`event_type`) | Target User | Required Payload Keys in `data` | Frontend Deep-Link Target |
|---|---|---|---|
| `OBJECTION_RAISED` | `APPLICANT` | `application_id`, `ticket_id`, `event_type`, `workflow_status`, `objection_reasons` | `/applicant/applications/:id` (shows objection banner) |
| `APPLICATION_APPROVED` | `APPLICANT` | `application_id`, `ticket_id`, `event_type`, `workflow_status` | `/applicant/applications/:id` |
| `APPLICATION_REJECTED` | `APPLICANT` | `application_id`, `ticket_id`, `event_type`, `workflow_status`, `rejection_reason` | `/applicant/applications/:id` |
| `VOLUNTEER_ASSIGNED` | `APPLICANT` | `application_id`, `ticket_id`, `event_type`, `workflow_status`, `volunteer_name` | `/applicant/applications/:id` |
| `TASK_ASSIGNED_TO_VOLUNTEER` | `VOLUNTEER` | `dispatch_id`, `application_id`, `ticket_id`, `event_type`, `workflow_status` | `/volunteer/tasks/:dispatchId` |
| `TASK_REOPENED_FOR_VOLUNTEER` | `VOLUNTEER` | `dispatch_id`, `application_id`, `ticket_id`, `event_type`, `workflow_status`, `reopen_reason` | `/volunteer/tasks/:dispatchId` (shows reopen warning banner) |
| `CASE_COMPLETED` | `APPLICANT` | `application_id`, `ticket_id`, `event_type`, `workflow_status` | `/applicant/applications/:id` |
| `DELIVERY_SUBMITTED` *(New)* | `RECEPTION`, `ADMIN` | `application_id`, `ticket_id`, `dispatch_id`, `volunteer_name`, `event_type` | `/reception/applications/:id` (for proof verification) |
| `AI_FAILED` *(New)* | `RECEPTION`, `ADMIN` | `application_id`, `ticket_id`, `event_type`, `error_message` | `/reception/applications/:id` (for manual requeue) |

---

## 4. `crisis_type` Allowed Values

### 4.1 Current Backend Definition
In `backend/src/ai_pipeline/contracts.py`:
```python
class CrisisType(str, Enum):
    FOOD = "food"
    MEDICAL = "medical"
    EDUCATION = "education"
    EMERGENCY_CASH = "emergency_cash"
    FLOOD_RELIEF = "flood_relief"
```

### 4.2 Requests:
1. **Add `shelter` and `other`**:
   Displaced families, house fire victims, and general welfare cases require `shelter` and `other`.
   ```python
   class CrisisType(str, Enum):
       FOOD = "food"
       MEDICAL = "medical"
       EDUCATION = "education"
       EMERGENCY_CASH = "emergency_cash"
       FLOOD_RELIEF = "flood_relief"
       SHELTER = "shelter"
       OTHER = "other"
   ```
2. **Case-Insensitive Input Parsing**:
   Ensure Pydantic accepts uppercase (`FOOD`, `MEDICAL`) and lowercase (`food`, `medical`) gracefully in `SubmitApplicationRequest`:
   ```python
   @field_validator("crisis_type", mode="before")
   def normalize_crisis(cls, v):
       if isinstance(v, str):
           return v.strip().lower()
       return v
   ```

---

## 5. Phone Normalisation Rules (Pakistan Standard)

### 5.1 Current Backend Logic
In `backend/src/users/schema.py`:
```python
def normalize_phone(raw: Optional[str]) -> Optional[str]:
    if raw is None:
        return None
    cleaned = raw.strip().replace(" ", "").replace("-", "").replace("(", "").replace(")", "")
    return cleaned or None
```
*Issue*: Does not canonicalize between `03001234567` and `+923001234567`. A user registered with `0300...` will not be matched against a case submitted with `+92300...`.

### 5.2 Requested Canonicalization
Standardize to E.164 Pakistani format (`+923xxxxxxxxx`, exactly 13 characters):
```python
import re

def normalize_phone(raw: Optional[str]) -> Optional[str]:
    if not raw:
        return None
    digits = re.sub(r"\D", "", raw)
    # 03001234567 (11 digits starting with 03) -> +923001234567
    if len(digits) == 11 and digits.startswith("03"):
        return "+92" + digits[1:]
    # 923001234567 (12 digits starting with 923) -> +923001234567
    if len(digits) == 12 and digits.startswith("923"):
        return "+" + digits
    # +923001234567
    if len(digits) == 12 and digits.startswith("92"):
        return "+" + digits
    # Fallback for international or non-standard
    if digits:
        return "+" + digits if raw.strip().startswith("+") else digits
    return None
```
Apply this uniformly across `users`, `volunteers`, `applications`, and `auth` endpoints.

---

## 6. File Upload Endpoint for Volunteer Delivery Proof

### 6.1 Current Backend State
`POST /api/v1/volunteer/tasks/{dispatch_id}/submit-completion` only accepts:
```json
{
  "completion_note": "Delivered ration pack to applicant.",
  "proof_url": "https://...",
  "notes": null
}
```
There is no backend multipart file upload endpoint to receive raw images directly.

### 6.2 Recommended Solution: Dedicated Multipart Endpoint
Provide a direct file upload endpoint on the FastAPI server:
- **Method & Route**: `POST /api/v1/volunteer/tasks/{dispatch_id}/upload-proof`
- **Auth**: `VOLUNTEER`
- **Content-Type**: `multipart/form-data`
- **Form Fields**:
  - `file`: Binary file stream (accepts `image/jpeg`, `image/png`, `image/webp`, max size 10MB)
- **Response (`201 Created`)**:
  ```json
  {
    "proof_url": "https://storage.raahai.org/proofs/disp_82910_proof.jpg",
    "filename": "disp_82910_proof.jpg",
    "content_type": "image/jpeg",
    "size_bytes": 1048576
  }
  ```

---

## 7. CORS Status Confirmation

### 7.1 Current Status in `backend/main.py`
```python
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["*"],
)
```
*Current Verdict*: Fully functional for all Flutter Web development ports (`http://localhost:*`, random debug ports, `127.0.0.1:8000`).

### 7.2 Production Recommendations
Prior to production deployment:
1. Replace `allow_origins=["*"]` with explicit production domains:
   ```python
   allow_origins=[
       "https://app.raahai.org",
       "https://admin.raahai.org",
       "https://volunteer.raahai.org",
       "http://localhost:3000",
       "http://localhost:8080",
   ]
   ```
2. If sessions or auth cookies are ever introduced, set `allow_credentials=True`.

---

## 8. Public Submit Endpoint (Unauthenticated Walk-ins & QR Posters)

### 8.1 Humanitarian Justification
Needy individuals, community elders, or field spotters scanning a QR code on a distribution banner often do not have an email/password account or the tech literacy to register first.

### 8.2 Endpoint Specification
- **Method & Route**: `POST /api/v1/public/applications`
- **Auth**: Unauthenticated (None).
- **Rate Limit**: 10 submissions per hour per IP (using `slowapi` or Redis token bucket).
- **Request Body**:
  ```json
  {
    "applicant_name": "Sultana Bibi",
    "phone": "03123456789",
    "location_text": "Basti Machi Goth, Sector 4, Karachi",
    "crisis_type": "food",
    "family_size": 5,
    "income_monthly": 0,
    "raw_input": "Bachon k liye ration nahi hai, shohar bimar hain.",
    "description": "Emergency food ration needed for family of 5."
  }
  ```
- **Backend Behavior**:
  1. Normalizes phone number.
  2. If a `User` with that phone already exists, associates submission with that user; otherwise, provisions an unverified `APPLICANT` guest record.
  3. Enqueues case into `AIWorker` queue.
- **Response (`201 Created`)**:
  ```json
  {
    "success": true,
    "ticket_id": "TKT-20261203-0891",
    "message": "Aap ki darkhwast darj kar li gayi hai. Ticket ID mehfooz rakhein."
  }
  ```

---

## 9. Bulk Import Endpoint (Spreadsheet Batch Ingestion)

### 9.1 Background
Receptionists and field officers frequently receive Excel (`.xlsx`) or CSV files from partner NGOs or local welfare committees containing dozens of relief requests.

### 9.2 Endpoint Specification
- **Method & Route**: `POST /api/v1/reception/bulk-upload`
- **Auth**: `RECEPTION`, `ADMIN`
- **Content-Type**: `multipart/form-data`
- **File Types**: `.csv`, `.xlsx` (max 5MB, up to 1000 rows per batch)
- **Supported Columns**:
  - `applicant_name` (optional)
  - `phone` (mandatory)
  - `location` / `city` (mandatory)
  - `crisis_type` (`food`, `medical`, etc.)
  - `description` / `notes` (mandatory)
  - `family_size` (optional, default 1)
  - `income_monthly` (optional, default 0)
- **Response (`200 OK`)**:
  ```json
  {
    "total_rows": 50,
    "imported_count": 48,
    "failed_count": 2,
    "created_tickets": [
      {"row": 2, "ticket_id": "TKT-20261203-0101", "applicant_name": "Ali Khan"},
      {"row": 3, "ticket_id": "TKT-20261203-0102", "applicant_name": "Fatima Begum"}
    ],
    "errors": [
      {"row": 15, "reason": "Missing phone number and description."},
      {"row": 32, "reason": "Invalid phone format '123'."}
    ]
  }
  ```

---

## 10. Push / Alerts for `DELIVERY_SUBMITTED` & `AI_FAILED`

### 10.1 `DELIVERY_SUBMITTED` Alert (Volunteer → Reception)
- **Trigger**: Volunteer calls `POST /volunteer/tasks/{dispatch_id}/submit-completion`.
- **Target Audience**: All active users with role `RECEPTION` or `ADMIN`.
- **Purpose**: Alert desk staff that field delivery is complete and proof is waiting for verification so the case can be closed promptly.
- **Push Notification Body**:
  - Title: `Delivery Proof Submitted`
  - Body: `Volunteer {volunteer_name} submitted delivery proof for ticket {ticket_id}. Please review and verify.`
  - Payload: `{"event_type": "DELIVERY_SUBMITTED", "application_id": str(app.id), "ticket_id": app.ticket_id, "dispatch_id": str(dispatch.id)}`

### 10.2 `AI_FAILED` Alert (AI Worker → Reception/Admin)
- **Trigger**: AI pipeline throws an unhandled exception or Gemini API returns an unrecoverable error during processing in `ai_worker.py`.
- **Target Audience**: All active users with role `RECEPTION` or `ADMIN`.
- **Purpose**: Prevent cases from getting stuck in limbo; notify staff immediately to open the case and manually triage or requeue.
- **Push Notification Body**:
  - Title: `AI Assessment Failed`
  - Body: `Case {ticket_id} could not be processed by AI pipeline. Manual review required.`
  - Payload: `{"event_type": "AI_FAILED", "application_id": str(app.id), "ticket_id": app.ticket_id}`

---

## Summary of Action Items for Backend Teammate
1. Add `"dispatch_id": str(dispatch.id)` to `extra_data` in `reception/service.py` for volunteer push notifications.
2. Add `shelter` and `other` to `CrisisType` in `backend/src/ai_pipeline/contracts.py`.
3. Standardize `normalize_phone` to Pakistani E.164 (`+923xxxxxxxxx`).
4. Implement multipart proof upload endpoint `POST /api/v1/volunteer/tasks/{dispatch_id}/upload-proof`.
5. Implement public submission endpoint `POST /api/v1/public/applications` (rate-limited).
6. Implement batch import endpoint `POST /api/v1/reception/bulk-upload`.
7. Add `DELIVERY_SUBMITTED` and `AI_FAILED` to `NotificationEvent` and dispatch push alerts to staff.
