# RaahAI — Backend ↔ Frontend Integration: Progress & Handoff

Branch: `feat/app-frontend`
Written for: an engineer picking up the integration work.
Status date: 4 Dec 2026

---

## 1. Summary

The v2 backend (`backend/src/`, FastAPI + MySQL/Postgres, JWT/RBAC, queued AI worker, FCM)
and the v2 Flutter app (`frontend/flutter_app/`, Riverpod + go_router + dio) are both already
on this branch. The Flutter app was built to `docs/RaahAI_Frontend_v2_Build_Plan.pdf`.
So the work is **verifying and fixing the integration**, not building it.

What has been done so far:

1. Audited the Flutter app against the backend source, field by field (contract below).
2. Got the backend running locally against MySQL and seeded demo accounts.
3. Captured real API responses (27 samples) from the live backend.
4. Brought the Flutter test suite from **23 → ~40 of 47 passing test files**.
5. Found and fixed **real app bugs** (layout and lifecycle), not just stale tests.

What has **not** been done: the end-to-end scenarios S1–S11 from the build plan (section 8) have
not been run against the live backend yet. Tests come first, then those scenarios.

---

## 2. Findings: the frontend already matches the backend contract

Compared against backend source, these all agree: error body shape, 422 list form, pagination
envelope (`pagination` + `data`), token response (`expires_in_minutes`), submit response
(`is_duplicate`, dedup returns **201**, not 409), dashboard keys, notification `unread_count`,
push payload keys, and every endpoint path (including `assign-volunteer`, `raise-objection`,
`reopen-task`, `requeue-ai`, `submit-completion`).

No v1 code (`ngo_id`, `assigned-ngo-id`, `/submit/raw`, Firestore, Sheets) remains in `lib/`.
The only leftover is `frontend/flutter_app/web/apply.html`, which still posts to the removed
`/api/v1/submit/raw` (see section 7).

### Backend facts worth knowing

| Topic | Fact |
|---|---|
| Error body | `{"success": false, "error": "<CODE>", "detail": "<string>"}` |
| 422 body | FastAPI default: `{"detail": [{"loc", "msg", ...}]}` (list, no `success`/`error`) |
| Invalid state errors | **400** `BAD_REQUEST` (never 409/422) |
| Dedup on submit | **201** with `is_duplicate: true`, returns the existing ticket (10-minute window) |
| Tokens | Access 60 min, refresh 30 days, refresh tokens are rotated |
| Phone | Normalised by stripping spaces/dashes only; `03xx` is **not** converted to `+92` |
| Volunteer task list | `status` filter is a **dispatch** status (`ASSIGNED`, `IN_PROGRESS`, …), not a workflow status |
| Volunteer push | Payload has `application_id` but **no `dispatch_id`**; the app resolves it after login |
| `requeue-ai` | Works from any status (docs say `AI_FAILED` only); returns an untyped dict |

---

## 3. Backend gaps (need a backend change or a decision)

1. **No proof-upload endpoint.** Volunteers can only paste a URL as `proof_url`
   (`PROOF_UPLOAD_ENDPOINT` is empty in the app). Needs a multipart upload endpoint, or Firebase Storage.
2. **No push to Reception** for `DELIVERY_SUBMITTED` or `AI_FAILED`; reception must refresh the queue.
3. **No public submit endpoint** and **no bulk import** endpoint (needed if `apply.html` / `upload.html` are revived).
4. `docs/backend_requests.md` lists the same requests; keep it as the source list for the backend owner.

---

## 4. Environment setup (how to run everything)

### Backend

The backend reads `backend/.env` (the root `.env` is the old v1 file; leave it alone).

```powershell
# from the repo root
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r backend\requirements.txt
copy backend\.env.example backend\.env
```

Edit `backend\.env`:

- `DATABASE_URL=mysql+aiomysql://USER:PASSWORD@localhost:3306/raahai` (must use `mysql+aiomysql://`).
  Prefer a password with only letters and numbers; if you need special characters, URL-encode them (`@` → `%40`).
- `LLM_MODE=mock` runs the AI pipeline deterministically with no Gemini key. Use `live` later with `GEMINI_API_KEY`.
- `PUSH_MODE=mock` until Firebase credentials are available.
- Set `JWT_SECRET_KEY` to a long random string.

Create the database in MySQL Workbench:

```sql
CREATE DATABASE raahai CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
```

Then:

```powershell
python -m alembic -c backend\alembic.ini upgrade head
python backend\extra\scripts\seed_rdbms.py      # NOTE: lives in backend\extra\scripts, not scripts\
python -m uvicorn backend.main:app --reload --port 8000
```

Check `http://localhost:8000/health` and `http://localhost:8000/docs`.

The seed script prints a harmless `RuntimeError: Event loop is closed` after "Seed completed
successfully." That is the aiomysql connection cleaning up; it does not affect the data.

Seed accounts (dev only): `admin@raahai.org / Admin@123`, `reception@raahai.org / Reception@123`,
`tariq.vol@raahai.org / Volunteer@123`, applicant `+923001112233 / User@123`.

### Flutter app

Windows needs **Developer Mode** enabled (`start ms-settings:developers`) for plugin symlinks.

```powershell
cd frontend\flutter_app
flutter pub get
flutter analyze        # currently: No issues found
flutter run --dart-define=API_BASE_URL=http://localhost:8000
# Android emulator: --dart-define=API_BASE_URL=http://10.0.2.2:8000
# Push is off unless you pass --dart-define=ENABLE_FCM=true and add Firebase config
```

### API samples

`scripts/capture_api_samples.py` calls the live backend and writes JSON to `docs/api_samples/`.
Some tests read those files (`reception_repositories_test`, `volunteer_task_models_test`).

**Important:** `.gitignore` ignores `*.json`, so `docs/api_samples/` is **not in git**. Regenerate it
on your machine (backend running, then `.venv\Scripts\python.exe scripts\capture_api_samples.py`),
or add a `!docs/api_samples/*.json` exception to `.gitignore` if the team wants to commit them.
The auth samples contain real tokens from a local dev database; redact them before committing
(replace JWTs with `<redacted-jwt>`).

---

## 5. Changes made on this branch (all uncommitted)

### Backend (1 file)

- `backend/alembic/env.py`: escape `%` as `%%` before `config.set_main_option(...)`. Without it,
  Alembic crashes with `invalid interpolation syntax` when the DB password is URL-encoded (`%40`).

### Flutter app: real bugs fixed

| Area | Bug | Fix |
|---|---|---|
| `reception_case_detail_screen.dart` | Bottom action bar used a bare `Center`, which expands to full height, leaving the case body 0 px tall | `Center(heightFactor: 1)` |
| `reception_case_detail_controller.dart` | Provider called `dispose` twice (`ref.onDispose(controller.dispose)` on a `StateNotifierProvider`) | Removed the redundant call |
| `in_app_push_banner.dart` | Dismiss button used a `tooltip`, which needs an `Overlay`; the banner is mounted above the `Navigator`, so a foreground push would throw | Removed tooltip, added `semanticLabel` |
| `AppButton` (`fullWidth` default `true`) placed in Rows / AppBar / dialogs | Infinite-width layout error | `fullWidth: false` in `reception_dashboard_screen`, `reception_case_queue_screen`, `volunteers_screen`, `confirm_dialog` (×2), `applicant_apply_screen` |
| Raw Material buttons (theme sets `minimumSize: Size.fromHeight(48)` = infinite width) in Rows / dialogs | Same | `minimumSize: Size(0, 48)` in `volunteer_detail_screen` (×3), `reception_case_detail_screen` (Reopen), `create_volunteer_screen` (Add) |
| `app_button.dart` | Long labels overflowed | Label wrapped in `Flexible` (max 2 lines, ellipsis) |
| `app_dropdown.dart` | Overflow in the queue filter bar | `isExpanded: true` |
| `empty_state.dart` | Overflow in short containers | Wrapped in `SingleChildScrollView` |
| `skeleton_box.dart` | `SkeletonCard(height: 110)` overflowed (content needs 120) | `ClipRect` + `OverflowBox` |
| `stat_tile.dart` | Trend badge overflowed at narrow widths | `Flexible` + ellipsis |
| `login_screen.dart` | "Need help? Create applicant account" row overflowed | `Row` → `Wrap` |
| `reception_walk_in_screen.dart` | Two Rows overflowed | `Flexible` / `Expanded` on the text |
| `reception_case_actions_sheet.dart` | `ListTile` / `CheckboxListTile` inside a colored container: ink invisible | Transparent `Material` under the sheet root |

**Known remaining pattern to watch:** the theme gives every Elevated/Outlined/Filled button an
infinite minimum width. Any new Material button inside a `Row`, `AppBar.actions` or `AlertDialog.actions`
needs `minimumSize: Size(0, 48)` (or use `AppButton(fullWidth: false)`).
`create_volunteer_screen_test` still reports a `ListTile` background warning, so another colored
parent probably exists there.

### Tests changed

- `widget_test.dart`: replaced the stale "RaahAI Frontend v2" placeholder check.
- Router / login / register / logout tests: replaced "find the placeholder text that equals the route path"
  with checks on the real router location (`routeInformationProvider.value.uri.path`).
- Many widget tests: added a taller viewport (`tester.view.physicalSize = Size(900, 2000)`), because the
  default 800×600 only builds the visible part of lists and forms.
- `reception_repositories_test`: ticket ids now come from the sample JSON instead of being hardcoded.
- `theme_test`: two plain `test()` converted to `testWidgets` (Google Fonts network fetch fails async in plain tests).
- `notifications_controller_test`: waits 300 ms instead of 20 ms.
- `router_test`: rewritten. The old version expected placeholder pages that show their own route path, which no longer exist.
  It now checks that every route in the table is registered (`router.configuration.findMatch(...)`) and that the 404 page and
  "Go Home" work, using bounded pumps because the splash screen animates forever. Passes (14 tests).
- Login tests for staff roles pump bounded frames, because the dashboard's 30-second refresh timer prevents `pumpAndSettle`.

---

## 6. Test status

`flutter analyze`: **No issues found.**

Per-file results from the last full sweep (before the final batch of fixes):

- **Passing:** about 37 of 47 files. The last batch (case detail, queue, admin users, AI trace drawer,
  submit proof, task detail, walk-in, router) was verified individually but not in a new full sweep.
  `theme_test` and `notifications_controller_test` were edited (see below) but **their re-run was not completed**,
  so treat them as unverified.
- **Still failing / not re-verified:**

| File | State |
|---|---|
| `test/features/auth/logout_test.dart` | **Hangs.** Cause found, fix not yet applied: the signed-in volunteer home keeps timers and HTTP requests alive, so `pumpAndSettle()` never returns. Replace both `await tester.pumpAndSettle();` calls in that file with a bounded loop: `for (var i = 0; i < 15; i++) { await tester.pump(const Duration(milliseconds: 100)); }`. Also stub the volunteer repositories, because these tests currently send real requests to `localhost:8000` when the backend is running. |
| `test/features/reception/create_volunteer_screen_test.dart` | 2 failures: `ListTile` background warning, and a validation message not found |
| `test/features/reception/volunteers_screen_test.dart` | 1 failure: empty-state text "No Volunteers Found" not found |
| `test/features/applicant/applicant_apply_screen_test.dart` | 1 failure: `pumpAndSettle` timeout |
| `test/features/applicant/applicant_resubmit_screen_test.dart` | 1 failure: `pumpAndSettle` timeout |

### How to run tests safely

- **Do not run the whole suite blindly.** A runaway test can write a multi-hundred-MB log
  (a semantics assertion loop caused by an invalid layout).
- Run one file at a time with a timeout: `flutter test --no-pub --timeout 45s test/path/to_test.dart`.
- Never use `Stop-Process` on all `dart` processes to clean up hung tests: it also kills the IDE's
  analyzer and Flutter daemon. Kill only the test's own process tree (`taskkill /PID <id> /T /F`).

---

## 7. Open decisions

1. `apply.html` / `upload.html` (Build Plan T7.1): retire, or rebuild against v2. Today `apply.html` calls a removed endpoint.
2. Proof upload approach (Build Plan T6.5): multipart endpoint (preferred), Firebase Storage, or paste-a-URL.
3. Whether to commit `docs/api_samples/` (see section 4).
4. Firebase: `google-services.json` and `firebase_options.dart` are not in the repo, so push only works when you add them and pass `ENABLE_FCM=true`.

---

## 8. Suggested next steps (in order)

1. Fix the five failing test files above (`logout_test` fix is described in the table), then re-run per-file and confirm all 47 pass.
   Tests that sign in as a staff or volunteer role should use bounded pumps instead of `pumpAndSettle`, and should stub their repositories.
2. Run the end-to-end scenarios from the build plan (T9.1) against the live backend, recording results:
   S1 applicant submit → approve; S2 AI objection → resubmit; S3 approve with volunteer → start → submit → complete;
   S4 reopen delivery; S5 reject; S6 manual objection; S7 walk-in; S8 token refresh/logout; S9 admin create/deactivate user;
   S10 requeue AI; S11 role guards.
3. Check Android: no `usesCleartextTraffic` setting was found, so `http://10.0.2.2:8000` may be blocked on release builds.
4. Resolve the backend gaps in section 3 with the backend owner.
5. Docs cleanup: `docs/03_frontend_v2_final_report.md` is unreliable (it names files and `/api/v2` paths that do not exist). Replace or delete it.
6. Commit on this branch and open a PR (the team rule is no direct pushes to `main`).
   Do not commit `.env` files, and do not commit generated plugin files that only changed because of `flutter pub get`.

---

## 9. Security notes

- `backend/.env` and the root `.env` must never be committed. Use synthetic data for demos.
- A local database password was pasted into a chat session during setup. It is a local-only dev
  database, but change it (`ALTER USER ... IDENTIFIED BY ...`) and update `backend/.env` before sharing the machine or repo.
