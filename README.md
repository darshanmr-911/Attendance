# AttendAlert

AttendAlert is a multi-college student attendance management platform. Phase 1 establishes the Flutter mobile application, Django REST API, PostgreSQL-ready configuration, and email-based JWT authentication. Attendance, college roles, and SMS delivery are intentionally out of scope.

## Technology

- **Mobile:** Flutter, Dart, Material 3, Riverpod, Dio, GoRouter, secure storage
- **Backend:** Python, Django, Django REST Framework, PostgreSQL, Simple JWT, django-filter, drf-spectacular

## Project layout

```text
AttendAlert/
├── backend/
│   ├── apps/
│   │   ├── authentication/
│   │   └── health/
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

## Phase 1 scope

- Health check and OpenAPI/Swagger documentation
- UUID-based custom user model and email/password authentication
- JWT login, refresh, logout (refresh-token blacklist), and profile endpoints
- Flutter login form, secure token storage, API error display, and authenticated dashboard placeholder

No attendance workflows, college roles, parent accounts, or SMS integrations are included.
