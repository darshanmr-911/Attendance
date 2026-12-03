# AttendAlert architecture

## Phase 1 boundaries

The backend exposes a versioned REST API under `/api/v1/`. Django settings are split into shared, development, and production modules. The authentication app owns the custom UUID user model, HOD/teacher roles, reusable permissions, and JWT endpoints; the health app owns the unauthenticated health check; the academics app owns department, academic year, semester, class/section, and subject records; the people app owns HOD-managed student records and teacher profiles; the assignments app links teachers to class/subject pairs; the attendance app records per-student status by assignment and date, supports atomic class-session entry, and provides scoped shortage analytics; and the reports app provides filtered attendance summaries and CSV export. Teachers can read academic setup, their own profile, and a limited roster only for assigned classes, and can record or review attendance only for their assignments. Guardian contact details remain HOD-only. Dashboard aggregates, PDF/Excel exports, and SMS are still to be implemented.

The Flutter app separates reusable configuration, networking, secure storage, and exceptions under `lib/core/`. Authentication UI/state lives under `lib/features/authentication/`; GoRouter redirects between login and the dashboard based on the asynchronous authentication state. The signed-in dashboard displays API health, assigned classes, attendance entry/correction, and shortage results. Broader management screens and background notifications await their remaining APIs and rules.

## Important decisions

- `AUTH_USER_MODEL` points to the custom email-based user before migrations are created. The initial migration must be applied before other environments migrate.
- User creation normalizes email addresses and uses Django's password hashers; passwords are never returned by the API.
- JWT refresh rotation and blacklist-after-rotation are enabled. Protected requests refresh expired access tokens; rejected refresh tokens clear the local session while transient refresh failures preserve it. Logout blacklists the submitted refresh token and requires it to belong to the authenticated user.
- Development defaults to SQLite so the API and tests can run without a local database service. Set `DB_ENGINE=postgresql` and PostgreSQL variables to use PostgreSQL. Production settings require PostgreSQL and a non-default secret.
- CORS is not wildcarded. Configure exact browser origins using `CORS_ALLOWED_ORIGINS`; native Flutter clients do not use browser CORS.
- Flutter's `flutter_secure_storage` stores JWT values using platform secure storage. Set the API URL at launch with `--dart-define=API_BASE_URL=...`.

## Request flow

Flutter form validation precedes a Dio request. The API returns a JWT pair on successful login; the access and refresh values are stored securely. The GoRouter redirects to the dashboard only after the authenticated state is established. API response details are converted into safe user-facing messages.

## Production considerations

Deploy behind HTTPS, configure trusted hosts and exact CORS/CSRF origins, supply secrets through the deployment environment, and run migrations as a release step. Configure a production-grade PostgreSQL service, backups, monitoring, and log retention before handling real student or parent data.
