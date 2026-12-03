# AttendAlert mobile app

This Flutter app provides role-aware attendance and academic management for
AttendAlert. It uses Riverpod for state, Dio for API requests, GoRouter for
navigation, and secure storage for JWT tokens. The root [setup guide](../documentation/setup.md)
covers prerequisites, backend setup, device networking, and test commands.

The public root page is accessible without signing in and uses clearly labeled
sample statistics and activity. Staff routes require an authenticated session;
the public page does not request or display student-level records.

## Features

- Email/password sign-in with automatic authenticated routing
- Teacher attendance entry, correction, shortage review, and assigned-class
  rosters
- HOD student, teacher, department, class, semester, subject, and teaching
  assignment management
- Scoped attendance audit history, parent SMS history, and grouped attendance
  reports
- CSV copy plus PDF and XLSX native sharing from report results
- Light and dark Material 3 themes with a saved preference
- A compact dashboard overflow menu for history, reports, SMS, and HOD tools

## Run locally

From this directory, install dependencies and launch on an available device:

```bash
flutter pub get
flutter devices
flutter run -d <device-id>
```

The default API URL is `http://10.0.2.2:8000/api/v1` on Android emulators and
`http://127.0.0.1:8000/api/v1` on iOS simulators and macOS. Override it for a
different backend with:

```bash
flutter run --dart-define=API_BASE_URL=http://<host>:8000/api/v1
```

See the setup guide for physical-device networking and Android signing details.

## Verify

```bash
flutter analyze
flutter test
```
