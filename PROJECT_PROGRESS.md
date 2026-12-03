# AttendAlert project progress

**Overall status: IN PROGRESS**

This checklist is based on the requirements in the project brief pasted into the development session. The referenced detailed specification was not attached, so requirements below follow the pasted feature list.

## Implemented baseline

- [x] Django project settings, SQLite development support, PostgreSQL configuration, health endpoint, OpenAPI routes.
- [x] Custom UUID user model and email/password JWT login, refresh, logout, and profile endpoints.
- [x] Track the Flutter project directly in the Attendance repository and restore analyzer/test health for the authenticated dashboard.
- [x] Initial backend API, architecture, and setup documentation.
- [x] Restore backend source and docs to the Attendance root and remove the tracked environment file from the current tree.
- [x] Add HOD/teacher roles, profile role output, and reusable backend permission classes.
- [x] Add HOD-managed department, academic year, and semester APIs with date and uniqueness validation.
- [x] Add HOD-managed class/section and subject APIs linked to academic records.
- [x] Add HOD-managed student records and teacher account/profile APIs with student privacy and teacher self-scoping.
- [x] Add HOD-managed class/subject teaching assignments and teacher-scoped roster reads.
- [x] Add teacher-scoped daily attendance entry, status validation, semester date bounds, and duplicate prevention.
- [x] Add attendance percentage and configurable shortage analytics scoped to teacher assignments.
- [x] Add atomic bulk attendance entry for an assigned class session.
- [x] Replace the nested Flutter gitlink with regular source files in the Attendance repository.
- [x] Attach the securely stored access token to authenticated Flutter API requests.
- [x] Add Flutter class attendance entry, correction, and shortage review for assigned classes.
- [x] Add filtered teacher/HOD attendance reports with JSON summaries and CSV/XLSX/PDF export.
- [x] Add HOD-managed student/subject enrollments with term validation and teacher-scoped reads.
- [x] Scope attendance rosters by subject enrollment and require active enrollment for attendance entry.
- [x] Add role-scoped aggregate dashboard summary API with recent attendance totals and shortage counts.

## Remaining work

- [x] Integrate aggregate dashboard summaries into the Flutter home screen.
- [x] Add HOD student search, creation, and editing in Flutter with role-gated navigation.
- [x] Add HOD teacher search, account creation, and profile editing in Flutter with role-gated navigation.
- [x] Add HOD department search, creation, and editing in Flutter with role-gated navigation.
- [x] Add HOD class/section, academic year/semester, and subject management screens in Flutter.
- [x] Add HOD teaching assignment management to complete the management navigation.
- [ ] Apply role permissions across all remaining management APIs and define department-level data scope.
- [x] Restrict teacher student-roster subject filters to matching active class assignments and validate subject IDs.
- [x] Add immutable attendance audit history for individual and batch create/update/delete operations, scoped HOD/teacher reads, and Flutter review.
- [ ] Add broader dashboard aggregates.
- [ ] Parent SMS integration with configured provider, delivery history, and failure handling; no simulated success.
- [x] Add dependency-free CSV, XLSX, and PDF attendance report exports with teacher/HOD scope and filtered report data.
- [ ] Add broader daily/monthly/student/subject/class/department report views.
- [ ] Add remaining Flutter management screens, search, and broader responsive navigation.
- [ ] Expand backend and Flutter automated tests; verify macOS and Android, and iOS where available.
- [ ] Complete setup and API documentation for the remaining implemented features.

## Verification baseline

- Django `manage.py check`: passed after dashboard summary changes.
- Django `manage.py makemigrations --check --dry-run`: no model/migration drift after the enrollment migration.
- Django `manage.py test`: 78 tests passed, including scoped aggregate dashboards, enrollment enforcement, attendance audit history, CSV/XLSX/PDF export, and teacher subject-filter authorization.
- Flutter 3.47.5 `flutter analyze`: passed; `flutter test`: 29 tests passed, including dashboard summaries, HOD department/student/teacher/class/academic calendar/subject/assignment management, attendance audit review, subject-filtered roster requests, JWT requests, batch entry, correction, and shortage review. Android/iOS/macOS builds were not run.
- SMS delivery and broader report views remain unimplemented.

## Known repository and security issues

- An earlier commit tracked `backend/.env`. The current recovery removes it from the tracked tree and restores `.env.example`; treat any credentials from the historical file as exposed and rotate them.
- The previous nested Flutter Git metadata was preserved locally at `/private/tmp/attendalert-mobile-git-backup`; no commits or pushes were made from that repository.

## Next task

Continue auditing management API permissions and department-level data scope.

## Latest feature commit

`1a7b1cb fix: scope student subject filters to teacher assignments` — pushed to `origin/main`.
