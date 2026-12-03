import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/app.dart';
import 'package:attend_alert/features/authentication/application/auth_controller.dart';
import 'package:attend_alert/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _AuthenticatedAuthController extends AuthController {
  @override
  Future<bool> build() async => true;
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

void main() {
  testWidgets('application opens the dashboard and fetches public health', (
    tester,
  ) async {
    var requestCount = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthenticatedAuthController.new),
          apiClientProvider.overrideWith((ref) {
            final dio = Dio(
              BaseOptions(baseUrl: 'http://127.0.0.1:8000/api/v1'),
            );
            dio.httpClientAdapter = _MockAdapter((options) {
              requestCount++;
              expect(options.method, 'GET');
              expect(options.path, '/health/');
              expect(options.headers.containsKey('Authorization'), isFalse);
              return ResponseBody.fromString(
                jsonEncode({'status': 'healthy', 'application': 'AttendAlert'}),
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            });
            return dio;
          }),
        ],
        child: const AttendAlertApp(),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('Log in'), findsNothing);
    expect(find.byTooltip('Log out'), findsOneWidget);
    expect(requestCount, 1);

    expect(find.text('AttendAlert API: healthy'), findsOneWidget);
    expect(
      find.text(
        'Attendance entry and shortage review will appear here.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('dashboard reports backend connection failures', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthenticatedAuthController.new),
          apiClientProvider.overrideWith((ref) {
            final dio = Dio(
              BaseOptions(baseUrl: 'http://127.0.0.1:8000/api/v1'),
            );
            dio.httpClientAdapter = _MockAdapter((options) {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              );
            });
            return dio;
          }),
        ],
        child: const AttendAlertApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(
      find.text(
        'Unable to reach AttendAlert. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Log in'), findsNothing);
  });
}
