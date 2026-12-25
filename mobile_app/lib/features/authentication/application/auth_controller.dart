import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../attendance/data/attendance_repository.dart';
import '../../dashboard/dashboard_controller.dart';
import '../../notifications/data/sms_notification_repository.dart';
import '../data/auth_repository.dart';

final authControllerProvider = AsyncNotifierProvider<AuthController, bool>(
  AuthController.new,
);

class AuthController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final requiresAuth = ref.watch(requiresAuthenticationProvider);
    if (!requiresAuth) {
      return true;
    }
    final revoked = ref.watch(deviceRevokedProvider);
    void clearSession() {
      _invalidateSessionCaches();
      state = const AsyncData(false);
    }

    revoked.addListener(clearSession);
    ref.onDispose(() => revoked.removeListener(clearSession));
    return ref.watch(authRepositoryProvider).hasSession();
  }

  void _invalidateSessionCaches() {
    ref.invalidate(authenticatedProfileProvider);
    ref.invalidate(dashboardSummaryProvider);
    ref.invalidate(teachingAssignmentsProvider);
    ref.invalidate(smsNotificationsProvider);
  }

  Future<void> login({required String email, required String password}) async {
    state = const AsyncLoading();
    try {
      await ref
          .read(authRepositoryProvider)
          .login(email: email, password: password);
      _invalidateSessionCaches();
      state = const AsyncData(true);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
    }
  }

  Future<void> enroll(String code) async {
    state = const AsyncLoading();
    try {
      await ref.read(authRepositoryProvider).enroll(code);
      _invalidateSessionCaches();
      state = const AsyncData(true);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
    }
  }

  Future<void> logout() async {
    state = const AsyncLoading();
    try {
      await ref.read(authRepositoryProvider).logout();
    } finally {
      _invalidateSessionCaches();
      state = const AsyncData(false);
    }
  }
}
