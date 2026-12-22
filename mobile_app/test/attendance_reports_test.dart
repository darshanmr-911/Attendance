import 'dart:convert';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/reports/data/attendance_report_repository.dart';
import 'package:attend_alert/features/reports/presentation/attendance_reports_screen.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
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
    final format = options.queryParameters['export'];
    if (format == 'csv') {
      return ResponseBody.fromBytes(
        utf8.encode('date,student_id,status\n2026-09-15,STU-1,present\n'),
        200,
        headers: {Headers.contentTypeHeader: ['text/csv; charset=utf-8']},
      );
    }
    return ResponseBody.fromBytes(
      format == 'pdf' ? [37, 80, 68, 70] : [80, 75, 3, 4],
      200,
      headers: {Headers.contentTypeHeader: ['application/octet-stream']},
    );
  }

  ResponseBody _jsonResponse(Object body) => ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: {Headers.contentTypeHeader: ['application/json']},
  );
}

class _FakeReportFileSharer implements ReportFileSharer {
  ReportExportFile? sharedFile;

  @override
  Future<void> share(ReportExportFile file) async {
    sharedFile = file;
  }
}

void main() {
  testWidgets('runs a report, copies CSV, and shares PDF and XLSX exports', (
    tester,
  ) async {
    final adapter = _ReportsAdapter();
    final fileSharer = _FakeReportFileSharer();
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api/v1'))
      ..httpClientAdapter = adapter;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWith((ref) => dio),
          reportFileSharerProvider.overrideWith((ref) => fileSharer),
        ],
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

    await tester.tap(find.byKey(const Key('report-export-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share PDF'));
    await tester.pumpAndSettle();

    expect(adapter.requests.last.queryParameters['export'], 'pdf');
    expect(fileSharer.sharedFile?.fileName, 'attendalert-attendance.pdf');
    expect(fileSharer.sharedFile?.mimeType, 'application/pdf');
    expect(fileSharer.sharedFile?.bytes, [37, 80, 68, 70]);
    expect(find.text('Opened the share sheet for PDF export.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('report-export-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share XLSX'));
    await tester.pumpAndSettle();

    expect(adapter.requests.last.queryParameters['export'], 'xlsx');
    expect(fileSharer.sharedFile?.fileName, 'attendalert-attendance.xlsx');
    expect(
      fileSharer.sharedFile?.mimeType,
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    expect(fileSharer.sharedFile?.bytes, [80, 75, 3, 4]);
    expect(find.text('Opened the share sheet for XLSX export.'), findsOneWidget);
  });
}
