# AttendAlert architecture

## Phase 1 boundaries

The backend exposes a versioned REST API under `/api/v1/`. Django settings are split into shared, development, and production modules. Existing account and role models remain for compatibility with stored records and protected API clients; the Flutter app does not use login. Development can create an in-memory single-teacher principal only when debug mode is on and both the client address and Host are loopback. The academics app owns department, academic year, semester, class/section, and subject records; the people app owns student records and legacy teacher profiles; the assignments app retains class/subject offering links referenced by attendance, with teacher associations optional for new local offerings; the attendance app records per-student status by offering and date, supports atomic class-session entry, and provides shortage analytics; the reports app provides filtered exports and summaries; and the notifications app records idempotent Twilio SMS attempts and retry state. Production APIs remain protected by JWT and role permissions.

The Flutter app separates configuration, networking, and exceptions under `lib/core/`. GoRouter opens the dashboard directly without a login screen or account token. The dashboard displays API health, configured class/subject attendance entry, shortage results, and monthly attendance trends. Student registration and attendance history remain available; teacher and HOD management screens are not part of the app. Parent SMS uses a configurable provider adapter, defaults off, and keeps delivery attempts separate from attendance writes; scheduled commands process shortage alerts and retries.

## Important decisions

- The custom user model and JWT configuration are retained for existing database relationships and protected API compatibility.
- `LOCAL_SINGLE_TEACHER_MODE` is development-only: it requires `DEBUG=True`, a loopback client address, and a loopback Host. The development server must bind to `127.0.0.1`; Android USB development uses `adb reverse`.
- Student and guardian records remain behind authenticated APIs outside local loopback development.
- Development defaults to SQLite so the API and tests can run without a local database service. Set `DB_ENGINE=postgresql` and PostgreSQL variables to use PostgreSQL. Production settings require PostgreSQL and a non-default secret.
- CORS is not wildcarded. Configure exact browser origins using `CORS_ALLOWED_ORIGINS`; native Flutter clients do not use browser CORS.

## Request flow

Flutter form validation precedes a Dio request. The local app sends no account credentials; Django grants the synthetic identity only to loopback requests in development. API response details are converted into safe user-facing messages.

## Production considerations

The no-login mobile mode is not suitable for remote or cloud deployment. Before any remote use, design and implement mobile authentication and authorization, retain protected student/guardian APIs, deploy behind HTTPS, configure trusted hosts and exact CORS/CSRF origins, supply secrets through the deployment environment, and run migrations as a release step.
