# AttendAlert architecture

## Phase 1 boundaries

The backend exposes a versioned REST API under `/api/v1/`. Django settings are split into shared, development, and production modules. The authentication app owns the custom UUID user model, department-linked HOD accounts, teacher roles and profiles, reusable permissions, and JWT endpoints; the health app owns the unauthenticated health check; the academics app owns department, academic year, semester, class/section, and subject records; the people app owns department-scoped student records and teacher profiles; the assignments app links teachers to class/subject pairs; the attendance app records per-student status by assignment and date, supports atomic class-session entry, and provides scoped shortage analytics; the reports app provides detailed filtered attendance exports and grouped day, month, student, subject, class, and department summaries; and the notifications app records idempotent Twilio SMS attempts, retry state, and scoped read-only history. HOD management, dashboard data, attendance records, audit history, SMS history, and reports are limited to the HOD's department. Teachers can read their own profile and assigned classes, subjects, enrollments, and rosters, and can record or review attendance only for their active assignments. Guardian contact details remain HOD-only.

The Flutter app separates reusable configuration, networking, secure storage, and exceptions under `lib/core/`. Its public root route displays a sample-data overview without making API requests or exposing student-level data. GoRouter redirects authenticated users from the public page or login to the signed-in dashboard, and redirects anonymous users away from all staff routes. Light and dark Material 3 themes are available; the selected theme is saved locally across app restarts. The signed-in dashboard displays API health, assigned classes, attendance entry/correction, shortage results, and monthly attendance trends. A single overflow menu groups attendance history, SMS history, reports, and (for HODs) academic and people management links so the app bar remains compact on narrow screens. Report filters request scoped grouped summaries; detailed filtered reports can be copied as CSV or shared as PDF/XLSX files. HOD management screens use backend department-scoped endpoints; HODs and teachers can review scoped SMS history in the mobile app. Parent SMS uses a configurable provider adapter, defaults off, and keeps delivery attempts separate from attendance writes; scheduled commands process shortage alerts and retries.

## Important decisions

- `AUTH_USER_MODEL` points to the custom email-based user before migrations are created. The initial migration must be applied before other environments migrate.
- User creation normalizes email addresses and uses Django's password hashers; passwords are never returned by the API.
- Each HOD user has a department foreign key. Unassigned HOD users fail closed on protected APIs; platform administrators assign or change this relationship through Django admin. Academic years and semesters are shared institutional calendars.
- JWT refresh rotation and blacklist-after-rotation are enabled. Protected requests refresh expired access tokens; rejected refresh tokens clear the local session while transient refresh failures preserve it. Logout blacklists the submitted refresh token and requires it to belong to the authenticated user.
- Development defaults to SQLite so the API and tests can run without a local database service. Set `DB_ENGINE=postgresql` and PostgreSQL variables to use PostgreSQL. Production settings require PostgreSQL and a non-default secret.
- CORS is not wildcarded. Configure exact browser origins using `CORS_ALLOWED_ORIGINS`; native Flutter clients do not use browser CORS.
- Flutter's `flutter_secure_storage` stores JWT values using platform secure storage. Set the API URL at launch with `--dart-define=API_BASE_URL=...`.

## Request flow

Flutter form validation precedes a Dio request. The API returns a JWT pair on successful login; the access and refresh values are stored securely. The GoRouter redirects to the dashboard only after the authenticated state is established. API response details are converted into safe user-facing messages.

## Production considerations

Deploy behind HTTPS, configure trusted hosts and exact CORS/CSRF origins, supply secrets through the deployment environment, and run migrations as a release step. Configure a production-grade PostgreSQL service, backups, monitoring, and log retention before handling real student or parent data.
