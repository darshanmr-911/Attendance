import 'dart:async';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
  test('does not attach an account token to local API requests', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final adapter = _CaptureAdapter();
    final dio = container.read(apiClientProvider)..httpClientAdapter = adapter;

    await dio.get<void>('/health/');

    expect(adapter.request?.headers.containsKey('Authorization'), isFalse);
  });
}
