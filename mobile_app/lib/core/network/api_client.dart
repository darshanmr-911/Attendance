import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/secure_token_storage.dart';

final apiClientProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(secureTokenStorageProvider);
  final apiUri = Uri.parse(AppConfig.apiBaseUrl);

  if (kReleaseMode && apiUri.scheme != 'https') {
    throw StateError(
      'AttendAlert requires an HTTPS API URL in release builds.',
    );
  }

  final baseOptions = BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    headers: const {'Accept': 'application/json'},
  );

  final dio = Dio(baseOptions);

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (kDebugMode) {
          debugPrint('[API] --> ${options.method} ${options.uri}');
        }

        final accessToken = await tokenStorage.readAccessToken();
        if (accessToken != null && accessToken.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $accessToken';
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
        handler.next(error);
      },
    ),
  );

  return dio;
});
