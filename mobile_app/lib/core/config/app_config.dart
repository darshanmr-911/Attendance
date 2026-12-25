import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppConfig {
  AppConfig._();

  static const _configuredApiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const _configuredRequireAuth = bool.fromEnvironment('REQUIRE_AUTH');

  static const localApiBaseUrl = 'http://127.0.0.1:8000/api/v1';
  static const defaultProductionApiBaseUrl =
      'https://attendalert-api-t18z.onrender.com/api/v1';

  /// Normalizes an API base URL so both bare domains
  /// (`https://attendalert-api-t18z.onrender.com`) and versioned URLs
  /// (`https://attendalert-api-t18z.onrender.com/api/v1/`) resolve consistently to
  /// `<origin>/api/v1`.
  static String normalizeApiBaseUrl(String rawUrl) {
    var trimmed = rawUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.isEmpty) return trimmed;
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null &&
        parsed.hasScheme &&
        parsed.host.isNotEmpty &&
        (parsed.path.isEmpty || parsed.path == '/')) {
      return '$trimmed/api/v1';
    }
    return trimmed;
  }

  static final String apiBaseUrl = _configuredApiBaseUrl.trim().isNotEmpty
      ? normalizeApiBaseUrl(_configuredApiBaseUrl)
      : (kReleaseMode ? defaultProductionApiBaseUrl : localApiBaseUrl);

  static bool isProductionApi(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !isLoopbackUrl(uri.toString()) &&
      !uri.host.startsWith('127.') &&
      !const {
        '10.0.2.2',
        '10.0.3.2',
        '0.0.0.0',
        'localhost.',
      }.contains(uri.host);

  static bool isLoopbackUrl(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return host == '127.0.0.1' || host == 'localhost' || host == '::1';
  }

  /// Production release builds and any non-loopback API URL require authentication.
  /// Local debug loopback sessions remain direct-to-dashboard unless
  /// `--dart-define=REQUIRE_AUTH=true` is passed.
  static bool get requiresAuthentication =>
      kReleaseMode || _configuredRequireAuth || !isLoopbackUrl(apiBaseUrl);
}

final requiresAuthenticationProvider = Provider<bool>(
  (ref) => AppConfig.requiresAuthentication,
);
