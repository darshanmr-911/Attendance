import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/authentication/application/auth_controller.dart';
import '../features/authentication/presentation/login_screen.dart';
import '../features/academics/department_management_screen.dart';
import '../features/academics/class_management_screen.dart';
import '../features/academics/term_management_screen.dart';
import '../features/academics/subject_management_screen.dart';
import '../features/academics/assignment_management_screen.dart';
import '../features/attendance/presentation/attendance_audit_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/dashboard/public_dashboard_screen.dart';
import '../features/notifications/presentation/sms_history_screen.dart';
import '../features/people/student_management_screen.dart';
import '../features/people/teacher_management_screen.dart';
import '../features/reports/presentation/attendance_reports_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authControllerProvider);
  final router = GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      if (authState.isLoading) return null;
      final authenticated = authState.asData?.value ?? false;
      final isPublic = state.matchedLocation == '/' || state.matchedLocation == '/login';
      if (!authenticated && !isPublic) return '/';
      if (authenticated && isPublic) return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const PublicDashboardScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: '/students',
        builder: (context, state) => const StudentManagementScreen(),
      ),
      GoRoute(
        path: '/teachers',
        builder: (context, state) => const TeacherManagementScreen(),
      ),
      GoRoute(
        path: '/departments',
        builder: (context, state) => const DepartmentManagementScreen(),
      ),
      GoRoute(
        path: '/classes',
        builder: (context, state) => const ClassManagementScreen(),
      ),
      GoRoute(
        path: '/academic-calendar',
        builder: (context, state) => const TermManagementScreen(),
      ),
      GoRoute(
        path: '/subjects',
        builder: (context, state) => const SubjectManagementScreen(),
      ),
      GoRoute(
        path: '/assignments',
        builder: (context, state) => const AssignmentManagementScreen(),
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
  ref.onDispose(router.dispose);
  return router;
});
