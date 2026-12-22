# AttendAlert

![AttendAlert CI](https://github.com/darshanmr-911/Attendance/actions/workflows/ci.yml/badge.svg?branch=main)

AttendAlert is a college attendance management platform in active development. The current implementation includes a Flutter mobile application, a Django REST API, PostgreSQL-ready configuration, email-based JWT authentication, department-scoped HOD and assignment-scoped teacher access, academic setup, student and teacher APIs, attendance entry and shortage APIs, CSV/XLSX/PDF attendance exports, and configurable parent SMS notifications through Twilio.

## Technology

- **Mobile:** Flutter, Dart, Material 3, Riverpod, Dio, GoRouter, secure storage
- **Backend:** Python, Django, Django REST Framework, PostgreSQL, Simple JWT, django-filter, drf-spectacular

## Android APK Download

Download the latest Android release of AttendAlert.

<p align="center">
  <a href="https://github.com/darshanmr-911/Attendance/releases/latest/download/app-release.apk">
    <img src="https://img.shields.io/badge/Download-Android%20APK-brightgreen?style=for-the-badge&logo=android" alt="Download AttendAlert APK">
  </a>
</p>

**Installation instructions:**

1. Open the APK download link on your Android phone.
2. Download `app-release.apk`.
3. Open the downloaded file.
4. Allow installation from this source if Android requests permission.
5. Tap **Install** and launch AttendAlert.

**Note:** AttendAlert requires a reachable backend API for server-dependent features. Public use requires deploying the Django backend and configuring the app with the production API URL.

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
└── .gitignore
```

## Getting started

Follow [documentation/setup.md](documentation/setup.md) for PostgreSQL, environment, backend, and Flutter setup instructions. See [documentation/architecture.md](documentation/architecture.md) for implementation decisions and [documentation/api.md](documentation/api.md) for the versioned API.

## Current implementation

- Public unauthenticated landing dashboard with clearly labeled sample statistics and activity; administrative routes and student records remain authenticated
- Material 3 light and dark themes with a persisted user preference and in-app toggle
- Health check and OpenAPI/Swagger documentation
- UUID-based custom user model and email/password authentication
- JWT login, refresh, logout (refresh-token blacklist), and profile endpoints
- Department-scoped HOD and assignment-scoped teacher permissions across management, attendance, dashboard, audit, and report APIs
- Department, academic year, semester, class/section, and subject management APIs
- Department-scoped HOD student records and teacher account/profile management
- HOD-managed teaching assignments with teacher-scoped class rosters
- Daily and atomic bulk attendance APIs with teacher scoping and shortage analytics
- Filtered attendance reports with teacher-scoped JSON, CSV, XLSX, and PDF exports
- Grouped daily, monthly, student, subject, class, and department attendance summaries
- Flutter attendance reports with date filters, grouped summaries, CSV clipboard export, and PDF/XLSX sharing
- Immutable attendance audit history for individual and batch writes, with HOD-wide and teacher-own-action access
- Role-scoped aggregate dashboard summaries with recent daily activity and 12-month attendance trends in the API and Flutter dashboard
- Configurable Twilio parent SMS alerts for absence and attendance shortage, with idempotent history and bounded retries
- HOD and teacher Flutter access to scoped parent SMS delivery history
- Responsive dashboard navigation groups attendance history, SMS history, reports, and HOD management links in a single menu
- Student/subject enrollment management and enrollment-aware attendance rosters
- Flutter login form, secure token storage, role-aware dashboard, HOD student/teacher/academic setup and assignment management, class attendance entry/correction, shortage review, and attendance history

See [PROJECT_PROGRESS.md](PROJECT_PROGRESS.md) for implementation status and remaining operational work. SMS sends remain disabled until credentials are configured; production use still requires deployment safeguards.

GitHub Actions runs backend and Flutter checks on pushes and pull requests to `main`, including OpenAPI validation, Django deployment security checks with generated CI-only credentials, and an Android debug build.
