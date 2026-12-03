import 'dart:io';

class AppConfig {
  AppConfig._();

  static const _configuredApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  static final apiBaseUrl = _configuredApiBaseUrl.isNotEmpty
      ? _configuredApiBaseUrl
      : 'http://${Platform.isAndroid ? '10.0.2.2' : '127.0.0.1'}:8000/api/v1';

  static const androidEmulatorApiBaseUrl = 'http://10.0.2.2:8000/api/v1';
  static const simulatorApiBaseUrl = 'http://127.0.0.1:8000/api/v1';

  static String physicalDeviceApiBaseUrl(String host) =>
      'http://$host:8000/api/v1';
}
