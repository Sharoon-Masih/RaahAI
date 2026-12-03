# Migration Mapping: Old Calls to Backend v2

**Date**: 2 Dec 2026  
**Document**: `docs/02_map_old_calls.md`  
**Purpose**: Comprehensive audit and mapping of every legacy network, header, and Firestore call in the existing frontend to the new RaahAI v2.0 backend contract.

---

## 1. Executive Summary of Flagged Items

1. **`POST /submit/raw`**:
   * **Action**: **Rewrite**
   * **Old**: `POST /submit/raw` with `{ raw_input, submission_source: 'flutter_app' }`.
   * **New v2**: 
     * For Applicants: `POST /api/v1/applications` with `{ raw_input, applicant_name, phone, location_text, crisis_type, family_size, income_monthly, description }`.
     * For Reception walk-in cases: `POST /api/v1/reception/applications`.
2. **`assigned-ngo-id` Header & `ngo_id` Query Params**:
   * **Action**: **Delete**
   * **Old**: Front-end stored `assigned_ngo_id` in secure storage and sent `assigned-ngo-id` on every HTTP request.
   * **New v2**: Authentication is purely JWT Bearer token (`Authorization: Bearer <access_token>`). Roles and permissions (RBAC) are embedded in JWT and enforced on server. No NGO scoping header is used in v2.
3. **Direct Firestore / Firebase Proxy Calls**:
   * **Action**: **Rewrite to MySQL/RDBMS Endpoints (Keep old code untouched until replacement verified; delete in T8.7)**
   * **Old**: Endpoints `/firebase/cases`, `/firebase/cases/{id}`, `/firebase/volunteers`, `/firebase/update-case-status`, `/firebase/stats`.
   * **New v2**:
     * Applications queue: `GET /api/v1/reception/applications`
     * Application details: `GET /api/v1/applications/{id}` (Applicant) / `GET /api/v1/reception/applications/{id}` (Reception)
     * Volunteer list: `GET /api/v1/volunteers`
     * Status updates: Action-specific endpoints (e.g. `POST /api/v1/reception/applications/{id}/approve`, `POST .../assign-volunteer`, etc.)
     * Stats/Dashboard: `GET /api/v1/dashboard/summary`
4. **Old `submission_source` Values**:
   * **Action**: **Rewrite**
   * **Old**: `'flutter_app'` / `'web_form'`
   * **New v2**: Allowed enums: `USER_APP`, `RECEPTION`.
5. **Google Sheets / Spreadsheet Ingestion (`/submit/spreadsheet`)**:
   * **Action**: **Delete from mobile / Flag as legacy backend gap**
   * Backend v2 does not provide a streaming batch spreadsheet upload endpoint in the v2 API contract. Direct Google Sheets sync is handled server-side. Batch ingestion UI in mobile is disabled/retired.

---

## 2. Complete Mapping Matrix

| Old Call / Method | Old Path / Mechanism | New Endpoint / Action | Role | Action (Keep / Rewrite / Delete) | Notes & Contract Changes |
|---|---|---|---|---|---|
| `POST /ngos/register` | `/ngos/register` | `POST /api/v1/auth/register` | Applicant | **Rewrite** | Only applicants self-register in v2. Staff/reception are created by Admin; volunteers by Reception. |
| `POST /ngos/login` | `/ngos/login` | `POST /api/v1/auth/login` | Any | **Rewrite** | Payload: `{ identifier, password }` where identifier = email or phone. Returns access & refresh tokens. |
| Token refresh | *(None - client used static mock)* | `POST /api/v1/auth/refresh` | Any | **New** | Rotated refresh token in body `{ refresh_token }`. |
| Logout | Client-side storage clear only | `POST /api/v1/auth/logout` | Any | **Rewrite** | Server logout accepting `{ refresh_token, fcm_token }`. |
| `POST /submit/raw` (Applicant) | `/submit/raw` | `POST /api/v1/applications` | APPLICANT | **Rewrite** | Replaced by structured / free text application submission. |
| `POST /submit/raw` (Walk-in) | `/submit/raw` | `POST /api/v1/reception/applications` | RECEPTION | **Rewrite** | Walk-in form with `submission_source: RECEPTION`. |
| `POST /submit/spreadsheet` | `/submit/spreadsheet` (multipart stream) | *None in v2* | RECEPTION | **Delete / Retire** | Flagged in Gap Report T0.4 / Phase 7. |
| `GET /applications` | `/applications` | `GET /api/v1/applications/my` | APPLICANT | **Rewrite** | Returns applicant's own submitted cases. |
| `GET /applications` (Staff) | `/applications` | `GET /api/v1/reception/applications` | RECEPTION / ADMIN | **Rewrite** | Filterable case queue for triage and reception workflow. |
| `GET /cases/{id}` | `/cases/{id}` | `GET /api/v1/applications/{id}` | APPLICANT | **Rewrite** | Applicant case view (redacted staff traces). |
| `GET /cases/{id}` (Staff) | `/cases/{id}` | `GET /api/v1/reception/applications/{id}` | RECEPTION / ADMIN | **Rewrite** | Full case view with AI assessment and agent traces. |
| `GET /firebase/volunteers` | `/firebase/volunteers` | `GET /api/v1/volunteers` | RECEPTION / ADMIN | **Rewrite** | MySQL-backed volunteer directory with availability & workload. |
| `POST /firebase/update-case-status` | `/firebase/update-case-status` | `POST /api/v1/reception/applications/{id}/approve`<br>`POST .../assign-volunteer`<br>`POST .../raise-objection`<br>`POST .../reject`<br>`POST .../complete` | RECEPTION / ADMIN | **Rewrite** | Granular state transition actions replacing generic Firestore mutation. |
| `GET /dashboard/summary` | `/dashboard/summary` | `GET /api/v1/dashboard/summary` | RECEPTION / ADMIN | **Rewrite** | Updated schema matching v2 metrics and pipeline stages. |
| `GET /firebase/stats` | `/firebase/stats` | `GET /api/v1/dashboard/summary` | RECEPTION / ADMIN | **Delete** | Redundant with `/dashboard/summary`. |
| `GET /firebase/cases` | `/firebase/cases` | `GET /api/v1/reception/applications` | RECEPTION / ADMIN | **Delete** | Replaced by standard reception queue. |
| *New in v2* | N/A | `GET /api/v1/users/me` | Any | **New** | Session restore and user profile endpoint. |
| *New in v2* | N/A | `PATCH /api/v1/users/me` | Any | **New** | Update user profile info. |
| *New in v2* | N/A | `GET /api/v1/volunteer/tasks` | VOLUNTEER | **New** | Volunteer active & assigned task list. |
| *New in v2* | N/A | `POST /api/v1/volunteer/tasks/{id}/start` | VOLUNTEER | **New** | Volunteer mark task IN_PROGRESS. |
| *New in v2* | N/A | `POST /api/v1/volunteer/tasks/{id}/submit-completion` | VOLUNTEER | **New** | Submit completion proof and notes. |
| *New in v2* | N/A | `GET /api/v1/notifications` | Any | **New** | User notification center with unread count. |

---

## 3. Transition Policy & Guardrails

* In accordance with Rule 9 of the Build Plan: **No old Firestore or `ngo_id` code will be deleted immediately**.
* Both sets of models/services will be kept isolated until new v2 implementations are completed and verified.
* Final cleanup of deprecated legacy code occurs in **Task T8.7**.
