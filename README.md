# AttendAlert

**Teacher preview branch** · [Enrollment, revocation and SMS setup](TEACHER_PREVIEW.md) · [Preview APK](https://github.com/darshanmr-911/Attendance/releases/download/preview-v1.1.0-rc.2/app-release.apk)

![AttendAlert CI](https://github.com/darshanmr-911/Attendance/actions/workflows/ci.yml/badge.svg?branch=main)

AttendAlert is a college attendance management platform with a Flutter mobile application and a Django REST Framework API. In production (HTTPS), multiple HODs and teachers sign in with email/password JWT authentication against a PostgreSQL-backed Django deployment, with encrypted mobile token storage, automatic token refresh, department/assignment data isolation, and Twilio parent SMS alerts. For private local development on `127.0.0.1`, loopback-only single-teacher mode opens directly to the dashboard without requiring a local database server.

## Technology

- **Mobile:** Flutter, Dart, Material 3 (`material_ui`), Riverpod, Dio, GoRouter, `flutter_secure_storage`
- **Backend:** Python, Django, Django REST Framework, PostgreSQL (`DATABASE_URL` / `psycopg`), Simple JWT, WhiteNoise, Gunicorn, `django-filter`, `drf-spectacular`, Twilio REST API

## Stable Android APK Download

The link below works once a signed release containing `app-release.apk` is published. Check [Releases](https://github.com/darshanmr-911/Attendance/releases) for availability.

<p align="center">
  <a href="https://github.com/darshanmr-911/Attendance/releases/latest/download/app-release.apk">
    <img src="https://img.shields.io/badge/Download-Android%20APK-brightgreen?style=for-the-badge&logo=android" alt="Download AttendAlert APK">
  </a>
</p>

- [Download app-release.apk](https://github.com/darshanmr-911/Attendance/releases/latest/download/app-release.apk)
- **Package** `com.attendalert.attend_alert`

**App requirements:**
- Android 7.0 (API 24) or newer (`arm64-v8a`, `armeabi-v7a`, or `x86_64`)
- Active internet connection to reach the HTTPS AttendAlert production API
- Staff account (HOD or Teacher) provisioned by your college administrator

**Installation steps:**
1. Open the APK download link above on your Android phone.
2. Download `app-release.apk`.
3. Open the downloaded APK from your browser downloads or Files app.
4. If prompted by Android, enable **Install unknown apps** for your browser/file manager.
5. Tap **Install**, open **AttendAlert**, and sign in with your staff email and password.

**Production backend connection:**
- Release builds enforce HTTPS (`kReleaseMode` rejects cleartext HTTP) and connect to the configured production API (`--dart-define=API_BASE_URL=https://<your-render-service>.onrender.com`, defaulting to `https://attendalert-api-t18z.onrender.com/api/v1`).
- Backend health check: `GET /api/v1/health/` (`{"status": "healthy", "application": "AttendAlert"}`).

Once deployed, the phone uses HTTPS directly. No USB, development tools, or running laptop are needed. Disable the browser’s install permission after installation. The old V1.0.0 debug APK uses a different signing certificate. Preserve any local data before uninstalling it. Signed updates require the same release key and a higher build number.

## Deploy the Django API

1. In Render, check existing services and databases first. Reuse the database and back it up before reviewing migrations. For a new installation, connect this repository and select the root `render.yaml` Blueprint on `main`. Check that both plans are free before applying. [Free services](https://render.com/docs/free) sleep after 15 minutes of inactivity and free PostgreSQL expires after 30 days. Arrange durable hosting and backups before using real records.
2. Render supplies the PostgreSQL connection, generated Django secret and external hostname. Production forces HTTPS and disables debug and single-teacher mode. Keep browser CORS empty unless an explicit trusted HTTPS frontend needs it. The build collects WhiteNoise assets and runs Django migrations before Gunicorn starts. Never commit local databases or environment files.
3. Store `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN` and `TWILIO_PHONE_NUMBER` in Render only. Keep notification flags false during validation. Enable the required attendance and shortage flags only after authorizing delivery and charges.
4. Confirm the assigned hostname matches `defaultProductionApiBaseUrl` in `mobile_app/lib/core/config/app_config.dart`. If different, update the HTTPS URL including `/api/v1` before building. Check that health returns 200 and an unauthenticated request to `/api/v1/people/students/` returns 401 or 403. Provision staff through a trusted administrator and verify sign-in, student access and attendance with synthetic records and SMS disabled.

## Publish Android updates

Increase both parts of `version` in `mobile_app/pubspec.yaml`. Keep the original keystore backed up privately. The repository Actions secrets are `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` and `ANDROID_STORE_PASSWORD`. Restrict release tag creation to trusted maintainers.

Run **AttendAlert CI** manually on `main` to install the signed candidate on an Android 15 emulator and verify the login screen without publishing. After live verification and passing main CI, push a matching tag such as `v1.0.2`. Actions checks the API, tests both projects, builds and checks the signed APK, then compares the draft download before publishing. The workflow follows redirects and checks for HTTP 200 and identical APK bytes. Confirm these checks passed before removing obsolete APK assets. Preserve tags and release history.

## Features
- Multi-user email/password JWT login, automatic refresh-token rotation, encrypted on-device token storage, and server-side logout blacklisting.
- Department-scoped HOD and assignment-scoped teacher access across academic setup, student/guardian management, period-wise attendance entry/correction, shortage analytics, immutable audit logs, Twilio parent SMS alerts with retry history, and CSV/XLSX/PDF report exports.

## Project layout

```text
AttendAlert/
├── backend/
│   ├── apps/
│   │   ├── authentication/
│   │   ├── academics/
│   │   ├── assignments/
│   │   ├── attendance/
│   │   ├── dashboard/
│   │   ├── health/
│   │   ├── notifications/
│   │   └── people/
│   ├── config/
│   │   └── settings/
│   ├── build.sh
│   ├── manage.py
│   ├── requirements.txt
│   └── .env.example
├── documentation/
│   ├── api.md
│   ├── architecture.md
│   └── setup.md
├── mobile_app/
│   ├── lib/
│   └── test/
├── render.yaml
└── .gitignore
```

## Getting started

Follow [documentation/setup.md](documentation/setup.md) for PostgreSQL, environment, backend, and Flutter setup instructions. See [documentation/architecture.md](documentation/architecture.md) for implementation decisions and [documentation/api.md](documentation/api.md) for the versioned API.

## Current implementation

- Direct-to-dashboard private single-teacher use with student/class totals, attendance summary, student registration/list, attendance entry, and history shortcuts
- Material 3 light and dark themes with a persisted user preference and in-app toggle
- Health check and OpenAPI/Swagger documentation
- Loopback-only local single-teacher API access in development; production APIs remain JWT-protected
- Existing role and account models retained for compatibility with stored attendance and assignment data
- Department, academic year, semester, class/section, and subject management APIs
- Student registration with USN duplicate checks, normalized E.164 student/guardian contact fields, and optional additional guardian contact
- Class/subject attendance options reuse existing offering records without requiring or exposing teacher assignment management in the app
- Daily and atomic bulk attendance APIs with teacher scoping and shortage analytics
- Filtered attendance reports with teacher-scoped JSON, CSV, XLSX, and PDF exports
- Grouped daily, monthly, student, subject, class, and department attendance summaries
- Flutter attendance reports with date filters, grouped summaries, CSV clipboard export, and PDF/XLSX sharing
- Immutable attendance audit history for individual and batch writes, with HOD-wide and teacher-own-action access
- Role-scoped aggregate dashboard summaries with recent daily activity and 12-month attendance trends in the API and Flutter dashboard
- Configurable Twilio parent SMS alerts on attendance submission for each distinct guardian number, plus attendance-shortage notifications, idempotent history, and bounded retries
- Local-only parent SMS delivery history
- Responsive dashboard navigation groups student records, attendance history, SMS history, and reports without teacher/HOD management screens
- Student/subject enrollment management and enrollment-aware attendance rosters
- Flutter direct-to-dashboard flow, student contact management, class attendance entry/correction, shortage review, and attendance history. Existing class and subject setup is retained; production requires staff sign-in. Staff accounts and assignments are managed separately.

See [PROJECT_PROGRESS.md](PROJECT_PROGRESS.md) for implementation status and remaining operational work. SMS sends remain disabled until credentials are configured; production use still requires deployment safeguards.

GitHub Actions runs backend and Flutter checks on pushes and pull requests to `main`, including OpenAPI validation, Django deployment security checks with generated CI-only credentials, and an Android debug build.
