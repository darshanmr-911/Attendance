# AttendAlert mobile app

This Flutter app provides private, single-teacher attendance management for
AttendAlert. It opens directly to the dashboard and uses loopback-only API
access during development. The root [setup guide](../documentation/setup.md)
covers prerequisites, USB reverse forwarding, and test commands.

The app has no staff login, teacher registration, HOD tools, or teacher
assignment screens. Student records and parent contacts are accessible only
through the local loopback development API.

## Features

- Subject-wise attendance entry, correction, shortage review, and class rosters
- Student registration, contact editing, search, and safe removal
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

Keep Django bound to `127.0.0.1:8000`. For Android development, connect over USB,
enable USB debugging, and run `adb reverse tcp:8000 tcp:8000`. The app uses
`http://127.0.0.1:8000/api/v1` by default. Do not point this no-login app at a
LAN or remote API. For a different local port, override the URL:

```bash
flutter run --dart-define=API_BASE_URL=http://<host>:8000/api/v1
```

See the setup guide for the full local workflow. Remote/cloud use requires
authentication and authorization changes before deployment.

## Verify

```bash
flutter analyze
flutter test
```
