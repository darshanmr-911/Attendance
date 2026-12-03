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
- [x] Add filtered teacher/HOD attendance reports with JSON summaries and CSV export.
- [x] Add HOD-managed student/subject enrollments with term validation and teacher-scoped reads.

## Remaining work

- [ ] Public dashboard with aggregate-only statistics, recent activity, and notification counts; make no private records public.
- [ ] Apply role permissions across all remaining management APIs and define department-level data scope.
- [ ] Apply enrollment records to attendance roster/entry validation; add attendance audit history beyond current record updates.
- [ ] Attendance audit history and broader dashboard aggregates.
- [ ] Parent SMS integration with configured provider, delivery history, and failure handling; no simulated success.
- [ ] Add PDF and Excel exports and broader daily/monthly/student/subject/class/department report views.
- [ ] Add Flutter profile-aware dashboard summaries, management screens, search, and broader responsive navigation.
- [ ] Expand backend and Flutter automated tests; verify macOS and Android, and iOS where available.
- [ ] Complete setup and API documentation for the implemented features.

## Verification baseline

- Django `manage.py check`: passed after enrollment changes.
- Django `manage.py makemigrations --check --dry-run`: no model/migration drift.
- Django `manage.py test`: 61 tests passed, including enrollment term validation, duplicate rejection, and teacher scoping.
- Flutter 3.47.5 `flutter analyze`: passed; `flutter test`: 12 tests passed, including JWT requests, roster loading, batch entry, correction, and shortage review. Android/iOS/macOS builds were not run.
- SMS delivery, PDF/Excel exports, and enrollment-aware attendance rosters remain unimplemented; assigned teachers currently see the full class roster.

## Known repository and security issues

- An earlier commit tracked `backend/.env`. The current recovery removes it from the tracked tree and restores `.env.example`; treat any credentials from the historical file as exposed and rotate them.
- The previous nested Flutter Git metadata was preserved locally at `/private/tmp/attendalert-mobile-git-backup`; no commits or pushes were made from that repository.

## Next task

Apply student/subject enrollments to attendance rosters, then build aggregate dashboard summaries.

## Latest published commit

`3b53ded feat: add scoped attendance reports and CSV export` — pushed to `origin/main` before this enrollment change.
