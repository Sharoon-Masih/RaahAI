# Existing App Audit (RaahAI Frontend v1)

**Date**: 2 Dec 2026  
**Document**: `docs/00_existing_app_audit.md`  
**Purpose**: Complete inventory of every screen, route, model, service, provider, widget, and package in the existing Flutter application (`frontend/flutter_app`).

---

## 1. Package & Architecture Overview

* **Flutter SDK constraint**: `^3.11.4`
* **State Management**: `provider: ^6.1.0` (MultiProvider at root in `main.dart`, `ChangeNotifierProvider`)
* **Routing**: Legacy Navigator 1.0 named routes (`/login`, `/register`, `/home`) + imperative `Navigator.push` / `pushNamedAndRemoveUntil`.
* **HTTP Client**: `http: ^1.2.0` (using standard `http.Client`)
* **Storage**: `flutter_secure_storage: ^9.0.0`
* **Styling & Fonts**: `google_fonts: ^6.1.0` (Syne for headings, IBM Plex Sans for body, IBM Plex Mono for IDs/code)
* **Charts**: `fl_chart: ^0.68.0`
* **Visual Effects**: `shimmer: ^3.0.0`
* **Other Dependencies**: `file_picker: ^8.0.0`, `intl: ^0.19.0`, `cupertino_icons: ^1.0.8`
* **Firebase / Firestore Usage in Frontend**: 
  * Currently **no direct Firestore SDK** (`cloud_firestore`) or Firebase SDK in `pubspec.yaml`.
  * The frontend communicates with backend Firebase proxy endpoints (e.g., `/firebase/cases`, `/firebase/volunteers`, `/firebase/update-case-status`) via `http`.
  * `google-services.json` / iOS plist are not yet configured for push messaging.

---

## 2. Complete File Inventory (`lib/`)

Every file under `lib/` (30 files total) is cataloged below:

| # | File Path | Type / Responsibility | Key Classes / Exports |
|---|---|---|---|
| 1 | `lib/main.dart` | App Entry Point & Root Shell | `RaahAiApp`, `AuthGateway`, `navigatorKey` |
| 2 | `lib/core/constants/api_constants.dart` | Endpoint Constants | `ApiConstants` (base URL, timeouts, legacy endpoints) |
| 3 | `lib/core/constants/app_colors.dart` | Theme & Palette Definitions | `AppColors` (statusColor, severityColor, crisisTypeColor) |
| 4 | `lib/core/constants/app_text_styles.dart` | Typography Definitions | `AppTextStyles` (Syne, IBM Plex Sans, IBM Plex Mono) |
| 5 | `lib/core/models/case_model.dart` | Case & Trace Data Models | `CaseObject`, `TraceObject` |
| 6 | `lib/core/models/dashboard_summary.dart` | Dashboard Aggregates | `DashboardSummary`, `CasesOverview`, `SeverityBreakdown`, `VolunteerMetrics`, `PerformanceMetrics`, `TimeMetrics`, `RecentCase`, `DashboardVolunteer` |
| 7 | `lib/core/models/ngo_model.dart` | Legacy NGO Auth Model | `NgoModel` |
| 8 | `lib/core/models/volunteer_model.dart` | Volunteer Data Model | `VolunteerModel` |
| 9 | `lib/core/providers/auth_provider.dart` | Auth State Management | `AuthProvider` (login, register, logout, checkAuthStatus) |
| 10 | `lib/core/providers/cases_provider.dart` | Applications & Filter State | `CasesProvider` (pagination, filters, status poll, submit) |
| 11 | `lib/core/providers/dashboard_provider.dart` | Dashboard State Management | `DashboardProvider` (fetchSummary) |
| 12 | `lib/core/services/api_service.dart` | HTTP Transport Layer | `ApiService` (get, post, sendMultipart, 401 callback) |
| 13 | `lib/core/services/auth_service.dart` | Auth Transport & Storage | `AuthService` (storage keys: jwt_token, assigned_ngo_id) |
| 14 | `lib/core/services/case_service.dart` | Case & Dispatch Transport | `CaseService` (listApplications, getCaseDetails, submitRawCase, submitSpreadsheet) |
| 15 | `lib/core/services/file_upload_service.dart`| Multipart File Upload | `FileUploadService` (uploadSpreadsheet stream) |
| 16 | `lib/core/utils/date_formatter.dart` | Date/Time String Utilities | `DateFormatter` (formatDateTime, formatDate, formatTimeAgo) |
| 17 | `lib/core/utils/status_helpers.dart` | UI Helpers for Status/Severity | `StatusHelpers` (getStatusIcon, getSeverityIcon, labels) |
| 18 | `lib/core/utils/validators.dart` | Form Input Validators | `Validators` (validateEmail, validatePassword, validatePhone) |
| 19 | `lib/features/applications/applications_screen.dart` | Applications List Screen | `ApplicationsScreen` (filter tabs, search, case card list) |
| 20 | `lib/features/applications/application_detail_screen.dart` | Case Detail Screen | `ApplicationDetailScreen` (pipeline trace, volunteer assignment) |
| 21 | `lib/features/auth/login_screen.dart` | NGO Login Screen | `LoginScreen`, `DotGridPainter`, `ShakeWidget`, `SlideUpWidget` |
| 22 | `lib/features/auth/register_screen.dart` | NGO Registration Screen | `RegisterScreen` (multi-step registration) |
| 23 | `lib/features/dashboard/dashboard_screen.dart` | Main NGO Analytics Dashboard | `DashboardScreen` (fl_chart metrics, quick actions) |
| 24 | `lib/features/home/home_shell.dart` | Bottom Navigation Shell | `HomeShell` (4 tabs: Dashboard, Applications, Submit, Profile) |
| 25 | `lib/features/profile/profile_screen.dart` | NGO Profile Screen | `ProfileScreen` (NGO details, public intake URL generator) |
| 26 | `lib/features/submit/submit_screen.dart` | Case Submission Screen | `SubmitScreen` (Raw text, spreadsheet upload, manual form) |
| 27 | `lib/shared/widgets/empty_state.dart` | Empty Placeholder Widget | `EmptyState` |
| 28 | `lib/shared/widgets/error_state.dart` | Error & Retry Widget | `ErrorState` |
| 29 | `lib/shared/widgets/loading_shimmer.dart` | Shimmer Skeleton Widgets | `LoadingShimmer` (list, grid, card, detail) |
| 30 | `lib/shared/widgets/raahdo_app_bar.dart` | Shared App Header | `RaahDoAppBar` |

---

## 3. Web & Legacy Static Files

* `web/apply.html`: Standalone vanilla HTML/JS applicant intake form allowing public submissions by appending `?ngo_id=<id>`. Makes direct calls to legacy endpoints (`/submit/raw`).
* `web/index.html`: Standard Flutter web host index.
* `web/manifest.json`: Web application manifest.
* Note: `upload.html` was mentioned in the build plan as a legacy bulk CSV/XLSX streaming page. It is not currently in `web/` (handled in Phase 7).

---

## 4. Current Theme Setup

* Defined manually in `main.dart` with dark theme default (`ThemeMode.dark`).
* Palette constants in `AppColors`:
  * Background: `#0A0F1E` (deep navy)
  * Surface: `#111827` / `#1A2235`
  * Primary Accent: `#00C896`
  * Critical: `#EF4444`
* Does **not** yet use the new RaahAI v2 Design System tokens (Emerald/Mint `#0E7C66`, Amber `#F5A524`, Plus Jakarta Sans / Inter, Light/Dark persistence, `ThemeExtension`).

---

## 5. Audit Summary & Readiness

All 30 Dart source files under `lib/` and existing web assets have been inventoried.
No hidden packages or orphan state stores exist.
The foundation is prepared for Task T0.2 (Mapping old calls to backend v2).
