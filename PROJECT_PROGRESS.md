# AttendAlert project progress

**Overall status: IN PROGRESS**

This checklist is based on the requirements in the project brief pasted into the development session. The referenced detailed specification was not attached, so requirements below follow the pasted feature list.

## Current operating mode

The current Flutter app opens directly to the dashboard with no account login.
Development API access uses a synthetic teacher identity only when Django debug
mode is enabled and both client address and Host are loopback. Do not bind this
mode to a LAN interface or proxy it publicly. Android development uses USB with
`adb reverse`; remote/cloud use requires a separate authenticated mobile design.
The older login and HOD checklist items below record prior implementation and do
not describe the current mobile UI.

## Implemented baseline

- [x] Django project settings, SQLite development support, PostgreSQL configuration, health endpoint, OpenAPI routes.
- [x] Custom UUID user model and email/password JWT login, refresh, logout, and profile endpoints.
- [x] Track the Flutter project directly in the Attendance repository and restore analyzer/test health for the authenticated dashboard.
- [x] Initial backend API, architecture, and setup documentation.
- [x] Restore backend source and docs to the Attendance root and remove the tracked environment file from the current tree.
- [x] Add HOD/teacher roles, profile role output, and reusable backend permission classes.
- [x] Add HOD-managed department, academic year, and semester APIs with date and uniqueness validation.
- [x] Add HOD-managed class/section and subject APIs linked to academic records.
- [x] Add HOD-managed student records and teacher account/profile APIs with student privacy and teacher self-scoping.
- [x] Add HOD-managed class/subject teaching assignments and teacher-scoped roster reads.
- [x] Add teacher-scoped daily attendance entry, status validation, semester date bounds, and duplicate prevention.
- [x] Add attendance percentage and configurable shortage analytics scoped to teacher assignments.
- [x] Add atomic bulk attendance entry for an assigned class session.
- [x] Replace the nested Flutter gitlink with regular source files in the Attendance repository.
- [x] Attach the securely stored access token to authenticated Flutter API requests.
- [x] Add Flutter class attendance entry, correction, and shortage review for assigned classes.
- [x] Add filtered teacher/HOD attendance reports with JSON summaries and CSV/XLSX/PDF export.
- [x] Add HOD-managed student/subject enrollments with term validation and teacher-scoped reads.
- [x] Scope attendance rosters by subject enrollment and require active enrollment for attendance entry.
- [x] Add role-scoped aggregate dashboard summary API with recent attendance totals and shortage counts.

## Remaining work

- [x] Integrate aggregate dashboard summaries into the Flutter home screen.
- [x] Add HOD student search, creation, and editing in Flutter with role-gated navigation.
- [x] Add HOD teacher search, account creation, and profile editing in Flutter with role-gated navigation.
- [x] Add HOD department viewing and editing in Flutter; department creation is platform-admin-only.
- [x] Add HOD class/section, academic year/semester, and subject management screens in Flutter.
- [x] Add HOD teaching assignment management to complete the management navigation.
- [x] Associate each HOD with one department and scope management, attendance, dashboard, audit, and report APIs accordingly; unassigned HODs fail closed.
- [x] Restrict teacher student-roster subject filters to matching active class assignments and validate subject IDs.
- [x] Add immutable attendance audit history for individual and batch create/update/delete operations, scoped HOD/teacher reads, and Flutter review.
- [x] Add a rolling 12-month dashboard attendance trend with zero-filled months and scoped aggregate rates.
- [x] Configurable Twilio parent SMS alerts for absences and attendance shortages, with idempotent history, provider-confirmed status, bounded retries, secure settings, and mocked tests.
- [x] Add dependency-free CSV, XLSX, and PDF attendance report exports with teacher/HOD scope and filtered report data.
- [x] Add grouped daily/monthly/student/subject/class/department attendance summary reports.
- [x] Add remaining Flutter management screens, search, and broader responsive navigation.
- [x] Add a Flutter screen for scoped parent SMS delivery history, provider state, and retry errors.
- [x] Add Flutter attendance reports with grouped summaries, date filters, and CSV clipboard export.
- [x] Add mobile XLSX/PDF report download and native sharing actions.
- [x] Expand backend and Flutter automated tests; verify Android, iOS simulator, and macOS debug builds.
- [x] Complete setup and API documentation for the implemented features, including attendance audit history, mobile navigation, report sharing, and SMS history.
- [x] Fix dashboard Students navigation and connect it to the HOD student-management screen.
- [x] Validate student USNs and E.164 phone numbers, show guardian details to HODs, confirm student deactivation, and preserve records on API deletion.
- [x] Cover student registration, guardian phone updates, and soft deletion with backend and Flutter tests.
- [x] Add an unauthenticated public dashboard with labeled demo data while protecting staff routes and private student records.
- [x] Add Material 3 light/dark themes with a persisted preference and visible theme toggle.
- [x] Make HSTS subdomain/preload settings opt-in and document production proxy and release checks.
- [x] Add complete request/response/filter metadata to the OpenAPI schema and resolve schema-generation warnings.
- [x] Add push/PR CI jobs for Django checks, OpenAPI validation, backend tests, Flutter analysis/tests, and Android debug builds; verify the first GitHub Actions run.
- [x] Run Django production `check --deploy` in CI with generated ephemeral credentials and secure HSTS settings; verify the hosted run.
- [x] Add production static asset serving with WhiteNoise and document the Gunicorn release command; verify `collectstatic` and backend tests.
- [x] Document optional Linux cron schedules for retry and shortage SMS management commands.

## Verification baseline

- Current local-mode verification: Django test suite passed (114 tests), Flutter analyzer passed, and Flutter tests passed (25 tests). The loopback no-account paths and remote/forwarded-request rejection are covered.
- Django `manage.py check`: passed after dashboard summary changes.
- Django `manage.py makemigrations --check --dry-run`: no model/migration drift after the enrollment migration.
- Django `manage.py check`: passed; `makemigrations --check --dry-run`: no drift; `manage.py test`: 100 tests passed, including dashboard monthly aggregates, SMS provider/retry/idempotency, report grouping, scope, and exports.
- OpenAPI `manage.py spectacular --validate --fail-on-warn`: passed with no schema warnings or errors; production `manage.py check --deploy`: passed with explicit production HSTS settings.
- Flutter 3.47.5 `flutter analyze`: passed; `flutter test`: 34 tests passed, including student registration and details, confirmed deactivation, persisted theme preference, public dashboard and demo-data access, dashboard monthly trends, scoped SMS history, grouped attendance report and CSV clipboard export, HOD management, attendance audit review, JWT requests, batch entry, correction, and shortage review.
- Flutter 3.47.5 debug builds: Android APK, iOS simulator app, and macOS app all built successfully with `share_plus` and `shared_preferences` registered.
- GitHub Actions run [#1](https://github.com/darshanmr-911/Attendance/actions/runs/47201549008): backend configuration/migration checks, strict OpenAPI validation, Django tests, Flutter analysis/tests, and Android debug APK build all passed on push commit `ad8de61`.
- GitHub Actions run [#3](https://github.com/darshanmr-911/Attendance/actions/runs/47203082162): production `check --deploy` reported no issues using generated CI-only credentials; Django tests, OpenAPI validation, Flutter analysis/tests, and Android debug APK build all passed on `e3c33f1`.
- GitHub Actions run [#5](https://github.com/darshanmr-911/Attendance/actions/runs/47205081586): production checks, WhiteNoise static collection and admin CSS response, Gunicorn WSGI config, Django tests, OpenAPI validation, Flutter analysis/tests, and Android APK build passed on `481a53a`. Local collection processed 154 files; the static response returned HTTP 200.
- GitHub Actions run [#7](https://github.com/darshanmr-911/Attendance/actions/runs/47206382374): full backend and Flutter pipeline, including deployment static/Gunicorn checks and Android APK, passed after the SMS cron documentation update.
- Narrow-screen Flutter navigation groups history, SMS, reports, and HOD management in a single overflow menu; `flutter analyze` and all 32 widget/unit tests passed after the change.
- SMS sending remains disabled by default and has not been verified against a live Twilio account; tests use mocked provider calls. Production deployment and live provider verification remain operational tasks.
- Student-management verification: Django `check` passed, 103 backend tests passed, and `makemigrations --check --dry-run` found no changes. Flutter analysis and all 34 tests passed; an Android debug APK built successfully. No Android device was connected for device-level verification.

## Known repository and security issues

- An earlier commit tracked `backend/.env`. The current recovery removes it from the tracked tree and restores `.env.example`; treat any credentials from the historical file as exposed and rotate them.
- Existing HOD accounts need their department assigned in Django admin after applying migration `0003_user_department`; unassigned HODs are denied protected API access.
- The previous nested Flutter Git metadata was preserved locally at `/private/tmp/attendalert-mobile-git-backup`; no commits or pushes were made from that repository.

## Next task

Choose the deployment host and scheduler to configure production task execution, backups, and runtime monitoring without guessing platform-specific settings.

## Latest feature commit

`a49bb36 test: cover guardian phone updates` — pushed to `origin/main`.
