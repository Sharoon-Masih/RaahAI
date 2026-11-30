# RaahAI Database Schema (PostgreSQL & MySQL 8+ Compatible)

All primary keys are UUIDs (`sqlalchemy.Uuid(as_uuid=True)` → native `UUID` on PostgreSQL, `CHAR(36)` on MySQL). JSON columns use `JSON().with_variant(JSONB(), "postgresql")`.

## Core Tables & Relationships
1. **`users`** — `id`, `full_name`, `email` (unique), `phone` (unique), `password_hash`, `role` (`APPLICANT | VOLUNTEER | RECEPTION | ADMIN`), `city`, `is_active`.
2. **`refresh_tokens`** — `user_id` FK → `users.id`, `token_hash` (unique), `expires_at`, `revoked_at`.
3. **`user_devices`** — `user_id` FK → `users.id`, `fcm_token` (`VARCHAR(512)` unique), `platform` (`ANDROID | IOS | WEB`), `is_active`, `last_seen_at`.
4. **`applications`** — `ticket_id` (unique), `applicant_user_id` FK → `users.id` (nullable for walk-in Reception entries), `submitted_by_user_id` FK → `users.id`, `submission_source` (`USER_APP | RECEPTION`), `raw_input`, `dedup_hash`, extracted case fields, `workflow_status`, `objection_source`, `objection_reasons` (JSON), `resubmission_count`, `reviewed_by_id` FK → `users.id`, `admin_notes`, `rejection_reason`.
5. **`ai_assessments`** (1-to-1 with `applications`) — `application_id` FK UNIQUE, `pipeline_status` (`QUEUED | RUNNING | COMPLETED | PARTIAL | FAILED`), validation outputs, severity score/level/time_sensitivity, `recommended_action_plan`, `recommended_resource`, `recommended_volunteer_id` FK → `volunteers.id`, `suggested_sms_draft`.
6. **`agent_traces`** (1-to-Many with `applications`) — `application_id` FK, `run_number`, `agent_name`, `action`, `reasoning`, `tool_calls`, `output_summary`.
7. **`volunteers`** — `user_id` FK (optional), `full_name`, `phone` (unique), `email`, `city`, `area`, `skills` (JSON), `is_available`, `active_assignments_count`, `created_by_id` FK → `users.id`.
8. **`dispatches`** — `application_id` FK, `active_application_id` (`UUID` unique, populated ONLY while `ASSIGNED`/`IN_PROGRESS`/`DELIVERY_SUBMITTED` so both PostgreSQL and MySQL enforce at most 1 active volunteer per application), `volunteer_id` FK, `assigned_by_id` FK, `status` (`ASSIGNED | IN_PROGRESS | DELIVERY_SUBMITTED | COMPLETED | REASSIGNED | CANCELLED`), `volunteer_instruction`, `sms_sent_text`, `started_at`, `delivery_submitted_at`, `delivery_note`, `proof_url`, `verification_note`.
9. **`application_status_logs`** — `application_id` FK, `from_status`, `to_status`, `changed_by_id` FK, `note`, `created_at`.
10. **`notifications`** — `user_id` FK, `application_id` FK, `event_type` (`OBJECTION_RAISED | APPLICATION_APPROVED | APPLICATION_REJECTED | VOLUNTEER_ASSIGNED | CASE_COMPLETED`), `title`, `body`, `data` (JSON), `delivery_status`, `fcm_message_id`, `error_message`, `is_read`.
