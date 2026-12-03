# API reference

All endpoints are rooted at `/api/v1/`. JSON is used for request and response bodies. Authenticated endpoints require `Authorization: Bearer <access-token>`.

## Health

`GET /api/v1/health/` — public liveness check.

```json
{"status": "healthy", "application": "AttendAlert"}
```

## Authentication

### Login

`POST /api/v1/auth/login/` — exchange email and password for a JWT pair.

```json
{"email": "admin@example.com", "password": "your-password"}
```

Success response:

```json
{"refresh": "<refresh-token>", "access": "<access-token>"}
```

Invalid credentials return HTTP 401. The response is intentionally the same for an
unknown email, an incorrect password, and an inactive account. Missing fields return
HTTP 400 with field-specific validation errors.

The login endpoint does not include public registration. To reset an existing
development account's password without changing or deleting the account, run
`cd backend && .venv/bin/python manage.py changepassword <email>`; Django prompts
securely for the new password and stores its normal password hash. If the account
does not exist, create a local test user interactively (with a hidden password
prompt) using the existing manager:

```sh
cd backend
.venv/bin/python manage.py shell -c 'from getpass import getpass; from django.contrib.auth import get_user_model; from django.contrib.auth.password_validation import validate_password; User = get_user_model(); email = input("Email: ").strip(); full_name = input("Full name: ").strip(); password = getpass("Password: "); validate_password(password, user=User(email=email, full_name=full_name)); User.objects.create_user(email=email, full_name=full_name, password=password)'
```

`create_user` hashes the password and creates active users by default. These
commands operate on the database selected by the current Django environment.

### Refresh

`POST /api/v1/auth/refresh/` — obtain a new access token. Refresh-token rotation is enabled; retain the returned refresh value.

```json
{"refresh": "<refresh-token>"}
```

### Logout

`POST /api/v1/auth/logout/` — authenticated; blacklist the refresh token belonging to the current user.

```json
{"refresh": "<refresh-token>"}
```

Success returns HTTP 205 with an empty body.

### Profile

`GET /api/v1/auth/profile/` — authenticated profile; returns `id`, `email`, `full_name`, `role` (`hod` or `teacher`), `department` (the assigned department ID for HOD accounts, otherwise null), and `date_joined`. A platform administrator assigns each HOD to one department in Django admin. An HOD account without a department cannot access protected APIs.

## Dashboard data

`GET /api/v1/dashboard/summary/` returns aggregate counts for students, teachers,
classes, subjects, and departments; today's attendance totals and percentage;
seven-day daily activity; a rolling 12-calendar-month attendance trend; and the
count of students below the configured attendance threshold. Monthly rows include
present, late, absent, and excused totals, eligible and attended session counts,
and attendance percentage. Empty months return zero counts and a null percentage.
The endpoint requires an HOD or teacher account. HODs receive
totals limited to their assigned department; teachers receive totals limited to
their own active teaching assignments. A platform superuser receives college-wide
totals. The response contains no student names or contact details.

## Academic management

Academic management endpoints require an authenticated account. HODs can list,
retrieve, and update only their assigned department. Only platform superusers can
create departments. Teachers can read the department on their teacher profile.
Academic years and semesters are shared institutional calendars; teachers can read
them, while HODs manage them. HODs manage classes and subjects only in their
department. Teachers can read classes and subjects only when they have matching
active teaching assignments.

- `/api/v1/academics/departments/` — department name, code, description, and active state.
- `/api/v1/academics/academic-years/` — academic year date range and current-year flag. At most one year can be current.
- `/api/v1/academics/semesters/` — semester number and date range within its academic year.
- `/api/v1/academics/classes/` — department, academic year, semester, class name, section, and optional capacity. The semester must belong to the selected year.
- `/api/v1/academics/subjects/` — department, semester, subject code, name, and credit count.

Class lists can be filtered by department, academic year, semester, and active state.
Subject lists can be filtered by department, semester, and active state. An
academic year with semesters cannot be deleted until its semesters are removed.

## Student and teacher management

People endpoints require authentication and HOD access for writes. HODs can
manage `/api/v1/people/students/` records and teacher profiles only within their
assigned department, including student and guardian contact fields. Teachers can
see roster fields only for students in classes and subjects they teach;
guardian and contact fields remain HOD-only. HODs can create teacher accounts
and profiles at `/api/v1/people/teachers/`; the submitted password is write-only.
A teacher can read only their own profile, while HODs can list and manage all
teacher profiles.

HODs manage student/subject enrollments at `/api/v1/people/enrollments/`. A
student and subject must belong to the same department and semester, and each pair
can be enrolled once. Teachers can list only active enrollments for their own
active class/subject assignments. Student roster requests accept a `subject`
filter to return only students actively enrolled in that subject.

HODs manage teaching assignments only in their department at
`/api/v1/assignments/teaching/`. Each class
and subject pair can have only one active teacher assignment. Teachers can list
and view only their own active assignments. A teacher can read a roster only for
a class with an active assignment; roster responses omit guardian and contact
fields. HODs retain full student record access.

## Attendance

`/api/v1/attendance/records/` supports authenticated list, retrieve, create,
update, and delete operations. Teachers can access records for their own active
assignments; HODs can review and manage records only in their department. Each record contains an
assignment, student, date, status (`present`, `absent`, `late`, or `excused`),
and optional note. The student must belong to the assignment's class, the date
must be within the semester, and only active assignments, classes, and students
with an active enrollment in the assigned subject accept new records. A student
can have at most one record per assignment per day;
the database also enforces this uniqueness. List endpoints support filters for
assignment, student, date, and status.

Teachers can submit one class session through
`POST /api/v1/attendance/records/batch/` with an assignment, date, and a non-empty
array of student/status/note entries. The endpoint validates every entry before
creating any records; invalid students or duplicate entries reject the whole
batch without partial writes.

`GET /api/v1/attendance/analytics/shortages/` reports students below the
configured attendance threshold by class, subject, and assignment. Present and
late count as attended; absent counts toward eligible sessions; excused records
are excluded. Teachers receive results only for their active assignments. HODs
receive results only for active assignments in their department. Set `ATTENDANCE_SHORTAGE_THRESHOLD` in the
backend environment (default `75`); an optional `threshold` query parameter can
override it for a report. Optional `assignment`, `class_section`, `subject`,
`date_from`, and `date_to` query parameters narrow the report.

### Attendance audit history

`GET /api/v1/attendance/audit/` returns immutable snapshots for attendance
creation, updates, and deletion. Each event includes its action timestamp,
actor, assignment, attendance record ID when it still exists, and old/new
attendance values. Deleted records retain their final snapshot. Teachers see
only events they created; HODs see events in their department; platform
superusers can see all events. Optional `assignment` and `action` filters
narrow the list (`action` is `created`, `updated`, or `deleted`). Results are
paginated with 100 events per page by default; `page_size` can be set up to 500.

## Reports

`GET /api/v1/reports/attendance/` returns attendance rows and status totals as
JSON. Add `export=csv`, `export=xlsx`, or `export=pdf` to download the same filtered report. All formats accept `assignment`, `class_section`, `department`, `subject`, `student`,
`date`, `date_from`, `date_to`, and `status` filters. Teachers only see records
for their own active assignments; HODs can review records in their department. Platform superusers can review all records. The export
contains attendance and academic identifiers, not student or guardian contact
details.

`GET /api/v1/reports/attendance/summary/` returns aggregate status counts and
attendance percentage. Use `group_by=day` (default), `month`, `student`,
`subject`, `class`, or `department`; the same assignment, class, department,
subject, student, `date_from`, and `date_to` filters are supported. Present and
late count as attended, absent counts as eligible, and excused records are
excluded from the percentage denominator. HOD and teacher visibility follows
the same scope as detailed attendance reports.

## SMS notification history

`GET /api/v1/notifications/sms/` lists provider attempts and status for
authorized users. HODs see notifications for their assigned department;
teachers see notifications for their active assignments. Teachers receive a
masked parent number and a filtered provider response. The read-only endpoint
supports `status`, `notification_type`, and `assignment` filters. A `sent` status
means the provider accepted the request and returned a message ID, not that the
SMS reached the handset. Absence and shortage settings and scheduled command
usage are described in [setup.md](./setup.md#parent-sms-notifications).

## API schema

- Swagger UI: `GET /api/v1/docs/`
- ReDoc: `GET /api/v1/redoc/`
- OpenAPI JSON: `GET /api/v1/schema/`

## Local mobile development

- macOS defaults to `http://127.0.0.1:8000/api/v1`.
- The Android emulator defaults to `http://10.0.2.2:8000/api/v1`.
- For a physical Android device, use the Mac's reachable LAN address with
  `--dart-define=API_BASE_URL=http://<mac-lan-ip>:8000/api/v1`, start Django
  listening on `0.0.0.0:8000`, and include that LAN address in
  `DJANGO_ALLOWED_HOSTS`. Android cleartext HTTP is enabled only in the debug
  manifest. macOS network-client access is enabled for both debug and release
  app targets.
