import 'dart:convert';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/reports/presentation/attendance_reports_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReportsAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.path == '/reports/attendance/summary/') {
      return _jsonResponse({
        'group_by': 'day',
        'count': 1,
        'results': [
          {
            'day': '2026-09-15',
            'total': 2,
            'present': 1,
            'late': 0,
            'absent': 1,
            'excused': 0,
            'attendance_percentage': 50.0,
          },
        ],
      });
    }
    expect(options.path, '/reports/attendance/');
    expect(options.queryParameters['export'], 'csv');
    return ResponseBody.fromBytes(
      utf8.encode('date,student_id,status\n2026-09-15,STU-1,present\n'),
      200,
      headers: {Headers.contentTypeHeader: ['text/csv; charset=utf-8']},
    );
  }

  ResponseBody _jsonResponse(Object body) => ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: {Headers.contentTypeHeader: ['application/json']},
  );
}

void main() {
  testWidgets('runs a grouped report and copies its filtered CSV export', (
    tester,
  ) async {
    final adapter = _ReportsAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api/v1'))
      ..httpClientAdapter = adapter;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWith((ref) => dio)],
        child: const MaterialApp(home: AttendanceReportsScreen()),
      ),
    );
    await tester.tap(find.byKey(const Key('report-run')));
    await tester.pumpAndSettle();

    expect(adapter.requests.single.path, '/reports/attendance/summary/');
    expect(adapter.requests.single.queryParameters['group_by'], 'day');
    expect(find.text('Daily report · 1 groups'), findsOneWidget);
    expect(find.text('2026-09-15'), findsOneWidget);
    expect(find.text('Present 1 · Late 0 · Absent 1 · Excused 0'), findsOneWidget);

    await tester.tap(find.byKey(const Key('report-export-csv')));
    await tester.pumpAndSettle();

    expect(adapter.requests.last.path, '/reports/attendance/');
    expect(find.text('Filtered CSV copied to clipboard.'), findsOneWidget);
  });
}
