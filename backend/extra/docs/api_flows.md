# RaahAI API Flows (User App & Reception App)

Base prefix: `/api/v1`

## 1. Auth & Devices (Both Apps)
- `POST /auth/register` — Register `APPLICANT` account (`email` or `phone` + `password`)
- `POST /auth/login` — Login using `identifier` (email or phone) + `password`
- `POST /auth/refresh` — Rotate refresh token
- `POST /auth/logout` — Revoke refresh token + optionally deactivate `fcm_token`
- `POST /notifications/devices` — Register/reassign FCM token for push notifications

## 2. User App & Public Flows (`APPLICANT`)
- `POST /public/applications` — Unauthenticated public submission (IP rate-limited, auto-links or provisions guest `APPLICANT`)
- `POST /applications` — Submit new application (`USER_APP` source) → queued for AI
- `GET /applications/my` — List user's own applications (`workflow_status`, `objection_reasons`, `severity_level`, `assigned_volunteer_name`)
- `GET /applications/{id}` — Full status timeline + objection details + assigned volunteer
- `PATCH /applications/{id}/resubmit` — Edit missing info on an `OBJECTION_RAISED` application → re-queues AI job with same `ticket_id`
- `GET /notifications` / `PATCH /notifications/{id}/read` / `POST /notifications/read-all`

## 3. Reception / Admin Flows (`RECEPTION` | `ADMIN`)
- `GET /reception/applications` — Queue with filters (`submission_source=USER_APP|RECEPTION`, `workflow_status`, `severity_level`, `crisis_type`, `search`, `sort_by=severity|urgency|latest`)
- `POST /reception/applications` — Enter walk-in/phone case (`RECEPTION` source)
- `GET /reception/applications/{id}` — Full case + AI recommendations + `agent_traces`
- `POST /reception/applications/{id}/approve` — Approve (`volunteer_id` optional) → Push notification
- `POST /reception/applications/{id}/assign-volunteer` — Assign or reassign volunteer → Push notification
- `POST /reception/applications/{id}/raise-objection` — Request missing info (`OBJECTION_RAISED`) → Push notification
- `POST /reception/applications/{id}/reject` — Reject with reason → Push notification
- `POST /reception/applications/{id}/complete` — Verify volunteer delivery & mark `COMPLETED` → Push notification to applicant
- `POST /reception/applications/{id}/reopen-task` — Reopen `DELIVERY_SUBMITTED` back to `IN_PROGRESS` → Push notification to volunteer
- `POST /reception/bulk-upload` — Bulk import `.csv` or `.xlsx` (max 5MB, 1000 rows) → queued for AI
- `POST /volunteers` (optional `password` for login) / `POST /volunteers/{id}/account` / `GET /volunteers` / `PATCH /volunteers/{id}` / `DELETE /volunteers/{id}`
- `GET /dashboard/summary` — Live SQL analytics
- `POST /users/staff` (`ADMIN` only) — Create `RECEPTION` or `ADMIN` accounts

## 4. Volunteer App Flows (`VOLUNTEER`)
- `GET /volunteer/tasks` — List tasks assigned to the logged-in volunteer (filterable by `status`)
- `GET /volunteer/tasks/{dispatch_id}` — View assigned task details, location, action plan & instructions
- `POST /volunteer/tasks/{dispatch_id}/start` — Mark task `IN_PROGRESS`
- `POST /volunteer/tasks/{dispatch_id}/upload-proof` — Upload delivery proof image (`image/jpeg|png|webp`, max 10MB) → returns `proof_url`
- `POST /volunteer/tasks/{dispatch_id}/submit-completion` — Submit delivery note & optional `proof_url` → `DELIVERY_SUBMITTED` (awaits Reception verification + alerts Reception/Admin)
