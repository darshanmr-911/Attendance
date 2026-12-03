# AttendAlert

AttendAlert is a college attendance management platform in active development. The current implementation includes a Flutter mobile application, a Django REST API, PostgreSQL-ready configuration, email-based JWT authentication, HOD/teacher roles, academic setup, student and teacher APIs, teacher-scoped class rosters, and attendance entry and shortage APIs. Flutter supports assigned-class attendance entry and shortage review; SMS delivery, exports, and broader management screens are still in progress.

## Technology

- **Mobile:** Flutter, Dart, Material 3, Riverpod, Dio, GoRouter, secure storage
- **Backend:** Python, Django, Django REST Framework, PostgreSQL, Simple JWT, django-filter, drf-spectacular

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

- Health check and OpenAPI/Swagger documentation
- UUID-based custom user model and email/password authentication
- JWT login, refresh, logout (refresh-token blacklist), and profile endpoints
- HOD and teacher role permissions
- Department, academic year, semester, class/section, and subject management APIs
- HOD-managed student records and teacher account/profile management
- HOD-managed teaching assignments with teacher-scoped class rosters
- Daily and atomic bulk attendance APIs with teacher scoping and shortage analytics
- Filtered attendance reports with teacher-scoped JSON results and CSV export
- Immutable attendance audit history for individual and batch writes, with HOD-wide and teacher-own-action access
- Role-scoped aggregate dashboard summaries with recent attendance totals
- Student/subject enrollment management and enrollment-aware attendance rosters
- Flutter login form, secure token storage, role-aware dashboard, HOD student/teacher/academic setup and assignment management, class attendance entry/correction, shortage review, and attendance history

See [PROJECT_PROGRESS.md](PROJECT_PROGRESS.md) for the remaining implementation plan. Production use still requires the remaining department-scope controls, delivery/export features, and deployment safeguards.
