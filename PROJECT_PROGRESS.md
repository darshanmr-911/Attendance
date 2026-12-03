# AttendAlert project progress

**Overall status: IN PROGRESS**

This checklist is based on the requirements in the project brief pasted into the development session. The referenced detailed specification was not attached, so requirements below follow the pasted feature list.

## Implemented baseline

- [x] Django project settings, SQLite development support, PostgreSQL configuration, health endpoint, OpenAPI routes.
- [x] Custom UUID user model and email/password JWT login, refresh, logout, and profile endpoints.
- [x] Flutter authentication flow, secure token storage, API client, and authenticated dashboard shell are present in the nested mobile checkout.
- [x] Initial backend API, architecture, and setup documentation.
- [x] Restore backend source and docs to the Attendance root and remove the tracked environment file from the current tree.
- [x] Add HOD/teacher roles, profile role output, and reusable backend permission classes.

## Remaining work

- [ ] Resolve repository layout: `mobile_app/` is a nested Git repository with a different origin and divergent history; root tracks only its gitlink and has no `.gitmodules` mapping. Keep all published work in `Attendance`.
- [ ] Public dashboard with aggregate-only statistics, recent activity, and notification counts; make no private records public.
- [ ] Apply role permissions to management APIs and define department-level data scope.
- [ ] Department, academic year, semester, class, section, subject, student, teacher, and assignment management.
- [ ] Attendance entry and editing with duplicate protection, history, status validation, threshold configuration, calculations, and shortage alerts.
- [ ] Parent SMS integration with configured provider, delivery history, and failure handling; no simulated success.
- [ ] Daily/monthly/student/subject/class/department/shortage reports and PDF, Excel, and CSV exports.
- [ ] Integrate backend workflows into Flutter with responsive navigation, search, forms, validation, loading/error/empty states, and light/dark themes.
- [ ] Expand backend and Flutter automated tests; verify macOS and Android, and iOS where available.
- [ ] Complete setup and API documentation for the implemented features.

## Verification baseline

- Django `manage.py check`: passed after RBAC changes.
- Django `manage.py makemigrations --check --dry-run`: no model/migration drift.
- Django `manage.py test`: 15 tests passed, including HOD/teacher permission and role-profile coverage.
- Flutter checks and platform builds: not run in this session.
- No management API, attendance workflow, SMS delivery, or report export implementation is present yet. Role checks exist as a foundation but are not applied to management endpoints yet.

## Known repository and security issues

- An earlier commit tracked `backend/.env`. The current recovery removes it from the tracked tree and restores `.env.example`; treat any credentials from the historical file as exposed and rotate them.
- The nested Flutter repository currently points to `darshanmr-911/AttendAlert`, not the required `darshanmr-911/Attendance` repository. Its changes must not be pushed from that nested repository.

## Next task

Add department and academic year/semester models with constraints, then build on them for class, subject, student, teacher, and assignment management.

## Latest published commit

`32b7c16 fix: restore backend project files and progress tracker` — pushed to `origin/main`.
