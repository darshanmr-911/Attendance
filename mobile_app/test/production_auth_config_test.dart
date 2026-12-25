import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/app.dart';
import 'package:attend_alert/core/config/app_config.dart';
import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/core/storage/secure_token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _InMemoryTokenStorage extends SecureTokenStorage {
  _InMemoryTokenStorage([Map<String, String>? initial])
    : _store = Map<String, String>.from(initial ?? {});

  final Map<String, String> _store;
  @override
  Future<String?> readDevice() async => _store['device'];
  @override
  Future<void> saveDevice(String value) async {
    _store['device'] = value;
  }

  @override
  Future<void> removeDevice() async {
    _store.remove('device');
  }

  @override
  Future<String?> readAccessToken() async => _store['jwt_access_token'];

  @override
  Future<String?> readRefreshToken() async => _store['jwt_refresh_token'];

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _store['jwt_access_token'] = accessToken;
    _store['jwt_refresh_token'] = refreshToken;
  }

  @override
  Future<void> clear() async {
    _store.clear();
  }
}

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final FutureOr<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return await handler(options);
  }
}

ResponseBody _json(Object? payload, int statusCode) {
  return ResponseBody.fromString(
    payload == null ? '' : jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  test('release API rejects local and emulator endpoints', () {
    for (final host in [
      'localhost',
      '127.0.0.1',
      '[::1]',
      '10.0.2.2',
      '10.0.3.2',
    ]) {
      expect(AppConfig.isProductionApi(Uri.parse('https://$host')), isFalse);
    }
    expect(
      AppConfig.isProductionApi(Uri.parse('http://api.example.org')),
      isFalse,
    );
    expect(
      AppConfig.isProductionApi(
        Uri.parse(AppConfig.defaultProductionApiBaseUrl),
      ),
      isTrue,
    );
  });

  test('AppConfig.normalizeApiBaseUrl appends /api/v1 to bare origins', () {
    expect(
      AppConfig.normalizeApiBaseUrl(
        'https://attendalert-api-t18z.onrender.com',
      ),
      'https://attendalert-api-t18z.onrender.com/api/v1',
    );
    expect(
      AppConfig.normalizeApiBaseUrl(
        'https://attendalert-api-t18z.onrender.com/',
      ),
      'https://attendalert-api-t18z.onrender.com/api/v1',
    );
    expect(
      AppConfig.normalizeApiBaseUrl(
        'https://attendalert-api-t18z.onrender.com/api/v1/',
      ),
      'https://attendalert-api-t18z.onrender.com/api/v1',
    );
    expect(
      AppConfig.isLoopbackUrl(
        'https://attendalert-api-t18z.onrender.com/api/v1',
      ),
      isFalse,
    );
    expect(AppConfig.isLoopbackUrl('http://127.0.0.1:8000/api/v1'), isTrue);
  });

  testWidgets(
    'production opens enrollment once, handles a bad code and revokes access',
    (tester) async {
      final storage = _InMemoryTokenStorage();
      var logoutCalled = false;

      final containerOverrides = [
        requiresAuthenticationProvider.overrideWithValue(true),
        secureTokenStorageProvider.overrideWithValue(storage),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...containerOverrides,
            apiClientProvider.overrideWith((ref) {
              final tokenStore = ref.watch(secureTokenStorageProvider);
              final dio = Dio(
                BaseOptions(
                  baseUrl: 'https://attendalert-api-t18z.onrender.com/api/v1',
                ),
              );
              dio.interceptors.add(
                InterceptorsWrapper(
                  onRequest: (options, handler) async {
                    if (!options.path.endsWith('/health/') &&
                        !options.path.endsWith('/auth/devices/enroll/') &&
                        !options.path.endsWith('/auth/refresh/')) {
                      final token = await tokenStore.readDevice();
                      if (token != null) {
                        options.headers['Authorization'] = 'Device $token';
                      }
                    }
                    handler.next(options);
                  },
                ),
              );
              dio.httpClientAdapter = _MockAdapter((options) {
                if (options.path == '/auth/devices/enroll/') {
                  final body = options.data as Map<String, dynamic>;
                  if (body['code'] != 'valid-code') {
                    return _json({
                      'detail': 'Invalid or expired enrollment code.',
                    }, 400);
                  }
                  return _json({'token': 'a' * 43}, 201);
                }
                if (options.path == '/health/') {
                  expect(options.headers.containsKey('Authorization'), isFalse);
                  return _json({
                    'status': 'healthy',
                    'application': 'AttendAlert',
                  }, 200);
                }
                if (options.path == '/dashboard/summary/') {
                  expect(
                    options.headers['Authorization'],
                    'Device ${'a' * 43}',
                  );
                  return _json({
                    'role': 'hod',
                    'counts': {
                      'students': 2,
                      'teachers': 1,
                      'classes': 1,
                      'subjects': 1,
                      'departments': 1,
                    },
                    'today': {
                      'present': 2,
                      'late': 0,
                      'absent': 0,
                      'attendance_percentage': '100.00',
                    },
                    'shortage_count': 0,
                    'recent_activity': <Object>[],
                  }, 200);
                }
                if (options.path == '/auth/devices/revoke/') {
                  logoutCalled = true;
                  return _json(null, 205);
                }
                return _json(<Object>[], 200);
              });
              return dio;
            }),
          ],
          child: const AttendAlertApp(),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Enroll this device'), findsOneWidget);
      expect(find.text('Log in'), findsNothing);
      await tester.enterText(find.byKey(const Key('device-code')), 'bad-code');
      await tester.tap(find.text('Enroll device'));
      await tester.pumpAndSettle();
      expect(find.text('Invalid or expired enrollment code.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('device-code')),
        'valid-code',
      );
      await tester.tap(find.text('Enroll device'));
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsOneWidget);
      expect(await storage.readDevice(), 'a' * 43);
      await tester.tap(find.byTooltip('Remove device'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove device'));
      await tester.pumpAndSettle();
      expect(logoutCalled, isTrue);
      expect(find.text('Enroll this device'), findsOneWidget);
      expect(await storage.readDevice(), isNull);
      expect(await storage.hasSession(), isFalse);
    },
  );

  test('a revoked device is cleared without a JWT retry', () async {
    final storage = _InMemoryTokenStorage({'device': 'a' * 43});
    final container = ProviderContainer(
      overrides: [secureTokenStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    final dio = container.read(apiClientProvider);
    var calls = 0;
    dio.httpClientAdapter = _MockAdapter((options) {
      calls++;
      expect(options.headers['Authorization'], 'Device ${'a' * 43}');
      return _json({'detail': 'Device access revoked.'}, 401);
    });
    await expectLater(
      dio.get<Object?>('/auth/profile/'),
      throwsA(isA<DioException>()),
    );
    expect(await storage.readDevice(), isNull);
    expect(container.read(deviceRevokedProvider).value, 1);
    expect(calls, 1);
  });

  test('apiClientProvider automatically refreshes an expired 401 access token and retries', () async {
    var refreshCalled = false;
    final refreshStorage = _InMemoryTokenStorage({
      'jwt_access_token': 'expired-token',
      'jwt_refresh_token': 'valid-refresh',
    });
    final container = ProviderContainer(
      overrides: [secureTokenStorageProvider.overrideWithValue(refreshStorage)],
    );
    addTearDown(container.dispose);

    final realDio = container.read(apiClientProvider);
    realDio.options.baseUrl =
        'https://attendalert-api-t18z.onrender.com/api/v1';
    realDio.httpClientAdapter = _MockAdapter((options) {
      if (options.path == '/auth/profile/') {
        if (options.headers['Authorization'] == 'Bearer expired-token') {
          return _json({'detail': 'Token is expired'}, 401);
        }
        if (options.headers['Authorization'] == 'Bearer rotated-access') {
          return _json({
            'id': '00000000-0000-0000-0000-000000000010',
            'email': 'hod@college.edu',
            'full_name': 'HOD User',
            'role': 'hod',
          }, 200);
        }
      }
      if (options.path == '/auth/refresh/') {
        refreshCalled = true;
        return _json({
          'access': 'rotated-access',
          'refresh': 'rotated-refresh',
        }, 200);
      }
      return _json({'detail': 'Unexpected'}, 404);
    });

    final profileResp = await realDio.get<Map<String, dynamic>>(
      '/auth/profile/',
    );
    expect(refreshCalled, isTrue);
    expect(profileResp.statusCode, 200);
    expect(await refreshStorage.readAccessToken(), 'rotated-access');
    expect(await refreshStorage.readRefreshToken(), 'rotated-refresh');
  });
}
