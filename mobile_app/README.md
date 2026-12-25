# AttendAlert mobile app

## Install the teacher preview

Follow the [device enrollment guide](../TEACHER_PREVIEW.md) for this branch.

## Install stable on Android

[Download app-release.apk](https://github.com/darshanmr-911/Attendance/releases/latest/download/app-release.apk) once the signed release is available. If GitHub returns 404, check [published releases](https://github.com/darshanmr-911/Attendance/releases) for a signed APK. The old debug build uses a different signing certificate.

Open the APK on Android 7 or later and follow the [installation instructions](../README.md#stable-android-apk-download). Sign in with your staff account over HTTPS. USB and a local server are only used for development.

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
`http://127.0.0.1:8000/api/v1` by default. Use the no-login mode only on loopback. For a different local port, override the URL:

```bash
flutter run --dart-define=API_BASE_URL=http://<host>:8000/api/v1
```

See the setup guide for the full local workflow. Release builds require HTTPS and staff authentication.

## Verify

```bash
flutter analyze
flutter test
```
