# Gap Report and Architectural Decisions (RaahAI Frontend v2)

**Date**: 2 Dec 2026  
**Document**: `docs/02_gap_report.md`  
**Purpose**: Document what is reusable, what is rebuilt, what is deleted, and align architectural decisions for Phase 1 onwards.

---

## 1. What is Reusable

1. **Clean UI Primitives & Domain Math**:
   * Pakistani phone number regex patterns in `core/utils/validators.dart`.
   * Date formatting routines in `core/utils/date_formatter.dart`.
   * General component structure of `EmptyState` and `ErrorState` (can be adapted into the Design System tokens).
2. **Core Domain Conceptual Models**:
   * `CaseObject` structure in `case_model.dart` is conceptually close to the 5-agent pipeline output, but updated to match the strict v2 SQLAlchemy/Pydantic schemas (`ApplicationSummaryResponse`, `ApplicationDetailResponse`, `AIAssessmentResponse`, `AgentTraceResponse`).
3. **FlChart Analytics Foundation**:
   * Dashboard metric cards and severity breakdown concepts in `dashboard_screen.dart`.

---

## 2. What is Rebuilt

1. **State Management & Dependency Injection**:
   * Migrated to **Riverpod** (`flutter_riverpod: ^2.6.1`) for robust asynchronous state, scoped providers, and seamless family providers (e.g. `applicationDetailProvider(id)`).
2. **Routing & Guards**:
   * Implemented on **GoRouter** (`go_router: ^14.6.2`) with declarative nested routes, adaptive role shells, path-based URL strategy on web, and redirect guards (`/login`, `/applicant/*`, `/volunteer/*`, `/reception/*`, `/admin/*`).
3. **Network Layer**:
   * Rebuilt on **Dio** (`dio: ^5.7.0`) with structured interceptors:
     * Bearer token injection.
     * Silent token refresh on 401 using a single-flight mutex lock.
     * Typed `AppException` mapping (network, timeout, 401, 403, 404, 409, 422, 5xx).
4. **Design System & Theming**:
   * Implement full Light and Dark theme with RaahAI v2 tokens (`#0E7C66` primary, `#F5A524` amber, `#7C3AED` AI purple).
   * Plus Jakarta Sans (headings) + Inter (body).
   * Shared component library (`AppButton`, `AppTextField`, `StatusChip`, `SeverityBadge`, `CaseCard`, `AICard`, `TimelineView`, `SkeletonBox`).
5. **Role-Specific Experiences**:
   * **Applicant**: Dual submit mode (Free text Roman Urdu/Urdu vs Step form), my applications, live status polling, objection resubmission banner and form.
   * **Reception & Admin**: Adaptive desktop/mobile table/cards, filter bar with URL sync, walk-in entry, volunteer picker, full AI traces view, actionable decision bottom sheets.
   * **Volunteer**: Task list, start delivery, completion proof upload, reopened task banner.
   * **Notifications**: Push handling (FCM), unread badges, notification centre.

---

## 3. What is Deleted (Deferred to T8.7)

* Deprecated NGO registration and login paths (`/ngos/register`, `/ngos/login`).
* `assigned-ngo-id` header injection and `assigned_ngo_id` storage keys.
* Legacy Firebase Firestore proxy endpoints (`/firebase/*`).
* Multipart streaming spreadsheet upload (`/submit/spreadsheet`).
* Direct hardcoded color hex values and non-token styling across screens.
* *Note*: In adherence to Rule 9, these files remain in place until their v2 counterparts are functional and verified. Cleanup occurs in T8.7.

---

## 4. Key Architectural Decisions (Approved Changes)

### 4.1 Proof Upload for Volunteer Delivery (Phase 6)
* **Approved Decision**:
  * **Default**: **Option B** (Upload image to Firebase Storage -> send resulting HTTPS `downloadURL` as `proof_url` to `POST /api/v1/volunteer/tasks/{dispatch_id}/submit-completion`).
  * **Local / Offline Dev**: **Option C** (direct test URL / string preview) only when Firebase Storage is not configured.
  * **Future**: Switch to **Option A** as soon as the backend teammate provides a dedicated multipart upload endpoint.

### 4.2 Fate of `apply.html` and `upload.html`

#### 4.2.1 `apply.html` (Public Web Form)
* **Background & v1 Behavior**:
  * In v1, `apply.html` was a standalone 910-line responsive HTML/CSS/JS file located in `frontend/flutter_app/web/apply.html`.
  * It was publicly accessible via web browsers, requiring a URL query parameter `?ngo_id=<uuid>` (e.g. `apply.html?ngo_id=...`).
  * It submitted raw Urdu/English text directly to `POST /api/v1/submit/raw` with `{ raw_input, submission_source: 'web_form', assigned_ngo_id }`.
  * It did not require user authentication (no JWT, no phone number verification, no applicant profile).
* **v2 Architectural Reality**:
  * In RaahAI v2, the backend completely removed the legacy `/api/v1/submit/raw` endpoint and `assigned_ngo_id`.
  * v2 introduces a strict multi-role relational model (`APPLICANT`, `RECEPTION`, `VOLUNTEER`, `ADMIN`).
  * The v2 submission endpoint `POST /applications` requires an authenticated user (`current_user = Depends(get_current_user)`), mapping the submission directly to the applicant's account, enabling tracking, real-time push/in-app status alerts, and objection responses.
* **Evaluation of Options**:
  1. *Option A: Retain / Rebuild Standalone Public HTML*:
     * **Rejected**. Standalone HTML duplicates design tokens, validation logic, and localization strings. Furthermore, without backend support for anonymous submissions or `assigned_ngo_id`, it cannot function against v2.
  2. *Option B: Replace with Login-Gated Flutter Route (`/applicant/apply`)*:
     * **Approved & Implemented**. Full Flutter v2 application submission is complete (Tasks T4.1–T4.5). It provides dual submission modes (Free-Text Roman Urdu AI intake with audio/character counting, and 4-step structured form), draft persistence, instant validation, and direct routing to `/applicant/applications/:id` for live status tracking.
  3. *Option C: Future Public Submission Endpoint (`POST /api/v1/public/applications`)*:
     * **Deferred to T7.2 Request List**. A true humanitarian platform often benefits from an unauthenticated public intake channel (e.g., QR codes on posters or WhatsApp links). This requires backend rate-limiting, CAPTCHA/anti-bot protection, and guest user provisioning. We formally request this endpoint in Task T7.2. When implemented, Flutter will support a public `/apply` web route sharing the same design system and widgets.
* **Lifecycle & Preservation (Rule 9)**:
  * Copied and preserved in `archive/apply.html` for historical reference and auditability.
  * Preserved in `frontend/flutter_app/web/apply.html` until Phase 8 to avoid any breaking changes to existing assets.
  * Scheduled for formal decommission and deletion in Task T8.7.

---

#### 4.2.2 `upload.html` (Bulk Spreadsheet Streaming Upload)
* **Background & Repository Investigation**:
  * The legacy build notes referenced an `upload.html` used for streaming bulk CSV/XLSX imports into the pipeline.
  * A comprehensive audit of the repository and git tree confirmed that `upload.html` does **not** exist as a standalone HTML file in the repository (the only matches were `_upload.py` inside Google Cloud SDK site-packages and `file_upload_service.dart` in Flutter).
* **v2 Architectural Reality**:
  * Backend v2 currently has no batch/bulk upload endpoint for applications or cases. All case creation occurs individually via `POST /applications` (applicant) or `POST /reception/applications/walk-in` (receptionist).
* **Evaluation of Options**:
  1. *Option A: Create a Standalone `upload.html`*:
     * **Rejected**. Building an unlinked HTML file with custom CSS and JS without backend API support creates dead maintenance burden.
  2. *Option B: Do Not Rebuild Standalone HTML — Integrate into Receptionist UI when Backend Ready*:
     * **Approved Architectural Decision**. Bulk intake is fundamentally an administrative/receptionist capability. When the backend provides a bulk ingestion endpoint, it will be built as an interactive modal / drag-and-drop zone directly inside the Receptionist Dashboard (`/reception/dashboard`) using Flutter's native web file picker and responsive data table.
* **Backend Action**:
  * Formally included in Task T7.2 Backend Request List (`POST /api/v1/reception/bulk-upload` accepting `.csv` and `.xlsx` with schema validation summary).

### 4.3 Target Platforms per Role
| Role | Primary Target Platforms | Secondary | Notes |
|---|---|---|---|
| **`APPLICANT`** | Android, iOS | Mobile Web | Clean mobile-first UX with Roman Urdu support |
| **`VOLUNTEER`** | Android, iOS | Mobile Web | On-the-ground task execution, camera proof capture |
| **`RECEPTION`** | Desktop Web, Windows / macOS | Tablet (iPad/Android) | Dense data table, sortable columns, keyboard-friendly triage |
| **`ADMIN`** | Desktop Web | Tablet | Staff management, user activation/deactivation |

### 4.4 Web Push Status
* **Decision**: **No Web Push in initial release**.
* Web push requires service workers and VAPID keys. Web clients will rely on reactive polling and WebSocket/REST refresh. Full FCM push is enabled for Android & iOS mobile clients (`ENABLE_FCM=true`).

### 4.5 CORS Status
* **Verified in `backend/main.py`**:
  * `allow_origins=["*"]`
  * `allow_credentials=False`
  * `allow_methods=["*"]`
  * `allow_headers=["*"]`
  * `expose_headers=["*"]`
* **Status**: Fully configured and unrestricted for local development and web hosting across ports 8000, 3000, 5000, and Flutter web random debug ports.

---

## 5. Next Steps

* **Phase 1: Foundation and Design System**:
  * **T1.1**: Project setup, dependencies (Riverpod 2.6.1, GoRouter 14.6.2, Dio 5.7.0), environment config (`--dart-define`), directory structure.
  * **T1.2**: Themes, tokens, and `ThemeExtension`.
  * **T1.3**: Shared component library and `/dev/gallery`.
  * **T1.4**: GoRouter skeleton with 404 page.
  * **T1.5**: Adaptive role shells.
