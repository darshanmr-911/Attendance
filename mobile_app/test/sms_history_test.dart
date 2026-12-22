import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/notifications/presentation/sms_history_screen.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SmsAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.path, '/notifications/sms/');
    return ResponseBody.fromString(
      jsonEncode([
        {
          'id': 4,
          'notification_type': 'absence',
          'status': 'failed',
          'student_id': 'STU-4',
          'student_name': 'Student Four',
          'recipient': '••••3210',
          'attempt_count': 2,
          'provider_message_id': '',
          'last_error': 'Provider unavailable',
          'created_at': '2026-12-04T10:30:00Z',
        },
      ]),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  testWidgets('SMS history shows provider state and the masked parent number', (
    tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api/v1'))
      ..httpClientAdapter = _SmsAdapter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWith((ref) => dio)],
        child: const MaterialApp(home: SmsHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Parent SMS history'), findsOneWidget);
    expect(find.text('Student Four · Absence alert'), findsOneWidget);
    expect(find.textContaining('Parent ••••3210'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.textContaining('Attempts: 2'), findsOneWidget);
    expect(find.textContaining('Provider unavailable'), findsOneWidget);
    expect(find.textContaining('+919876543210'), findsNothing);
  });
}
