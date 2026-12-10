import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/attendance/presentation/attendance_audit_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/notifications/presentation/sms_history_screen.dart';
import '../features/people/student_management_screen.dart';
import '../features/reports/presentation/attendance_reports_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/dashboard',
    routes: [
      GoRoute(path: '/', redirect: (context, state) => '/dashboard'),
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
