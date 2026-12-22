import 'package:attend_alert/core/theme/theme_mode_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads system mode and persists theme changes across containers', () async {
    SharedPreferences.setMockInitialValues({});
    final firstContainer = ProviderContainer();
    addTearDown(firstContainer.dispose);

    expect(
      await firstContainer.read(themeModeControllerProvider.future),
      ThemeMode.system,
    );
    await firstContainer.read(themeModeControllerProvider.notifier).toggle();
    expect(
      await firstContainer.read(themeModeControllerProvider.future),
      ThemeMode.dark,
    );

    final secondContainer = ProviderContainer();
    addTearDown(secondContainer.dispose);
    expect(
      await secondContainer.read(themeModeControllerProvider.future),
      ThemeMode.dark,
    );
    await secondContainer.read(themeModeControllerProvider.notifier).toggle();
    expect(
      await secondContainer.read(themeModeControllerProvider.future),
      ThemeMode.light,
    );
  });
}
