class AppConfig {
  AppConfig._();

  static const _configuredApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  static final apiBaseUrl = _configuredApiBaseUrl.isNotEmpty
      ? _configuredApiBaseUrl
      : 'http://127.0.0.1:8000/api/v1';

  static const localApiBaseUrl = 'http://127.0.0.1:8000/api/v1';
}
