import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../models/auth_tokens.dart';
import '../storage/secure_token_storage.dart';

final secureTokenStorageProvider = Provider<SecureTokenStorage>(
  (ref) => SecureTokenStorage(),
);

final expiredSessionProvider = Provider<ValueNotifier<int>>((ref) {
  final signal = ValueNotifier(0);
  ref.onDispose(signal.dispose);
  return signal;
});

bool _isPublicPath(String path) =>
    path.endsWith('/auth/register/') ||
    path.endsWith('/auth/forgot-password/') ||
    path.endsWith('/health/') ||
    path.endsWith('/auth/login/') ||
    path.endsWith('/auth/refresh/');

final apiClientProvider = Provider<Dio>((ref) {
  final apiUri = Uri.parse(AppConfig.apiBaseUrl);

  if (kReleaseMode && !AppConfig.isProductionApi(apiUri)) {
    throw StateError(
      'AttendAlert requires an HTTPS API URL in release builds.',
    );
  }

  final storage = ref.watch(secureTokenStorageProvider);
  final baseOptions = BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    // Allow a sleeping Render service to start without replaying a POST.
    receiveTimeout: const Duration(seconds: kReleaseMode ? 90 : 15),
    headers: const {'Accept': 'application/json'},
  );

  final dio = Dio(baseOptions);
  final refreshDio = Dio(baseOptions);
  Future<String?>? activeRefresh;

  Future<String?> refreshAccessToken() {
    final existing = activeRefresh;
    if (existing != null) return existing;

    final future = () async {
      final refreshToken = await storage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        return null;
      }
      try {
        refreshDio.options.baseUrl = dio.options.baseUrl;
        refreshDio.httpClientAdapter = dio.httpClientAdapter;
        final response = await refreshDio.post<Map<String, dynamic>>(
          '/auth/refresh/',
          data: {'refresh': refreshToken},
        );
        final tokens = AuthTokens.fromJson(response.data ?? {});
        if (await storage.readRefreshToken() != refreshToken) return null;
        await storage.saveTokens(
          accessToken: tokens.access,
          refreshToken: tokens.refresh,
        );
        return tokens.access;
      } on DioException catch (error) {
        if (error.response?.statusCode == 401 ||
            error.response?.statusCode == 400) {
          if (await storage.readRefreshToken() == refreshToken) {
            await storage.clear();
            ref.read(expiredSessionProvider).value++;
          }
        }
        return null;
      } catch (_) {
        return null;
      } finally {
        activeRefresh = null;
      }
    }();

    activeRefresh = future;
    return future;
  }

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (_isPublicPath(options.path)) {
          options.headers.remove('Authorization');
        } else {
          final token = await storage.readAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          } else {
            options.headers.remove('Authorization');
          }
        }

        if (kDebugMode) {
          debugPrint('[API] --> ${options.method} ${options.uri}');
        }

        handler.next(options);
      },
      onResponse: (response, handler) {
        if (kDebugMode) {
          debugPrint(
            '[API] <-- ${response.statusCode} '
            '${response.requestOptions.method} '
            '${response.requestOptions.uri}',
          );
        }

        handler.next(response);
      },
      onError: (error, handler) async {
        final requestOptions = error.requestOptions;
        final statusCode = error.response?.statusCode;

        if (kDebugMode) {
          debugPrint(
            '[API] <-- ERROR '
            '${statusCode ?? error.type.name} '
            '${requestOptions.method} '
            '${requestOptions.uri}',
          );
        }

        final shouldRefresh =
            statusCode == 401 &&
            !_isPublicPath(requestOptions.path) &&
            requestOptions.extra['_retriedAfterRefresh'] != true;

        if (shouldRefresh) {
          final newAccessToken = await refreshAccessToken();
          if (newAccessToken != null && newAccessToken.isNotEmpty) {
            requestOptions.extra['_retriedAfterRefresh'] = true;
            requestOptions.headers['Authorization'] = 'Bearer $newAccessToken';
            try {
              final retryResponse = await dio.fetch<dynamic>(requestOptions);
              handler.resolve(retryResponse);
              return;
            } on DioException catch (retryError) {
              handler.next(retryError);
              return;
            }
          }
        }

        handler.next(error);
      },
    ),
  );

  return dio;
});
