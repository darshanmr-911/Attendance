import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/config/app_config.dart';
import '../features/academics/academic_setup_screen.dart';
import '../features/academics/class_management_screen.dart';
import '../features/academics/department_management_screen.dart';
import '../features/academics/subject_management_screen.dart';
import '../features/academics/term_management_screen.dart';
import '../features/attendance/presentation/attendance_audit_screen.dart';
import '../features/authentication/application/auth_controller.dart';
import '../features/authentication/presentation/enrollment_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/notifications/presentation/sms_history_screen.dart';
import '../features/people/student_management_screen.dart';
import '../features/reports/presentation/attendance_reports_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final requiresAuth = ref.watch(requiresAuthenticationProvider);
  final refreshNotifier = _RouterRefreshNotifier();

  if (requiresAuth) {
    ref.listen<AsyncValue<bool>>(
      authControllerProvider,
      (previous, next) => refreshNotifier.refresh(),
    );
  }

  final router = GoRouter(
    initialLocation: requiresAuth ? '/enroll' : '/dashboard',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      if (!requiresAuth) return null;
      final authState = ref.read(authControllerProvider);
      if (authState.isLoading) return null;
      final authenticated = authState.asData?.value ?? false;
      final isEnrollment = state.matchedLocation == '/enroll';
      if (!authenticated && !isEnrollment) return '/enroll';
      if (authenticated && isEnrollment) return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => requiresAuth ? '/enroll' : '/dashboard',
      ),
      GoRoute(
        path: '/enroll',
        builder: (context, state) => const EnrollmentScreen(),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: '/students',
        builder: (context, state) => const StudentManagementScreen(),
      ),
      GoRoute(
        path: '/students/add',
        builder: (context, state) =>
            const StudentManagementScreen(startInCreateMode: true),
      ),
      GoRoute(
        path: '/setup',
        builder: (context, state) => const AcademicSetupScreen(),
      ),
      GoRoute(
        path: '/setup/departments',
        builder: (context, state) =>
            const DepartmentManagementScreen(localSetup: true),
      ),
      GoRoute(
        path: '/setup/calendar',
        builder: (context, state) =>
            const TermManagementScreen(localSetup: true),
      ),
      GoRoute(
        path: '/setup/classes',
        builder: (context, state) =>
            const ClassManagementScreen(localSetup: true),
      ),
      GoRoute(
        path: '/setup/subjects',
        builder: (context, state) =>
            const SubjectManagementScreen(localSetup: true),
      ),
      GoRoute(
        path: '/attendance-audit',
        builder: (context, state) => const AttendanceAuditScreen(),
      ),
      GoRoute(
        path: '/sms-history',
        builder: (context, state) => const SmsHistoryScreen(),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) => const AttendanceReportsScreen(),
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });
  return router;
});
