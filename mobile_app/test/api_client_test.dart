import 'dart:async';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/core/storage/secure_token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryTokenStorage extends SecureTokenStorage {
  _MemoryTokenStorage(this.accessToken)
    : super(const FlutterSecureStorage());

  final String? accessToken;

  @override
  Future<String?> readAccessToken() async => accessToken;
}

class _CaptureAdapter implements HttpClientAdapter {
  RequestOptions? request;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  test('adds the stored access token as a bearer header', () async {
    final container = ProviderContainer(
      overrides: [
        secureTokenStorageProvider.overrideWithValue(
          _MemoryTokenStorage('access-token-value'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final adapter = _CaptureAdapter();
    final dio = container.read(apiClientProvider)..httpClientAdapter = adapter;

    await dio.get<void>('/health/');

    expect(adapter.request?.headers['Authorization'], 'Bearer access-token-value');
  });

  test('does not add authorization when no access token exists', () async {
    final container = ProviderContainer(
      overrides: [secureTokenStorageProvider.overrideWithValue(_MemoryTokenStorage(null))],
    );
    addTearDown(container.dispose);
    final adapter = _CaptureAdapter();
    final dio = container.read(apiClientProvider)..httpClientAdapter = adapter;

    await dio.get<void>('/health/');

    expect(adapter.request?.headers.containsKey('Authorization'), isFalse);
  });
}
