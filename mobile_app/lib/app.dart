import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_controller.dart';
import 'routing/app_router.dart';

class AttendAlertApp extends ConsumerWidget {
  const AttendAlertApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeControllerProvider);
    return MaterialApp.router(
      title: AppConstants.applicationName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode.asData?.value ?? ThemeMode.system,
      routerConfig: router,
    );
  }
}
