import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/app.dart';
import 'package:attend_alert/features/authentication/application/auth_controller.dart';
import 'package:attend_alert/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _AuthenticatedAuthController extends AuthController {
  @override
  Future<bool> build() async => true;
}

class _AnonymousAuthController extends AuthController {
  @override
  Future<bool> build() async => false;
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
  testWidgets('anonymous users see a public demo dashboard without API data', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AnonymousAuthController.new),
        ],
        child: const AttendAlertApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('College attendance, at a glance'), findsOneWidget);
    expect(find.text('Illustrative demo data'), findsOneWidget);
    expect(find.text('1,240'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.textContaining('Student names, contact details'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);

    await tester.tap(find.byKey(const Key('public-dashboard-login')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.tap(find.text('View public dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Illustrative demo data'), findsOneWidget);
  });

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
              Object response;
              if (options.path == '/health/') {
                expect(options.method, 'GET');
                expect(options.headers.containsKey('Authorization'), isFalse);
                response = {'status': 'healthy', 'application': 'AttendAlert'};
              } else if (options.path == '/dashboard/summary/') {
                response = {
                  'role': 'hod',
                  'counts': {
                    'students': 0,
                    'teachers': 0,
                    'classes': 0,
                    'subjects': 0,
                    'departments': 0,
                  },
                  'today': {
                    'present': 0,
                    'late': 0,
                    'absent': 0,
                    'attendance_percentage': null,
                  },
                  'shortage_count': 0,
                  'recent_activity': <Object>[],
                };
              } else if (options.path == '/auth/profile/') {
                response = {
                  'id': '00000000-0000-0000-0000-000000000001',
                  'email': 'hod@example.com',
                  'full_name': 'HOD',
                  'role': 'hod',
                };
              } else {
                expect(
                  options.path,
                  anyOf(
                    '/assignments/teaching/',
                    '/academics/classes/',
                    '/academics/subjects/',
                    '/people/students/',
                  ),
                );
                response = [];
              }
              return ResponseBody.fromString(
                jsonEncode(response),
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
    expect(requestCount, 6);

    expect(find.text('AttendAlert API: healthy'), findsOneWidget);
    expect(find.text('College overview'), findsOneWidget);
    expect(find.byKey(const Key('management-menu')), findsOneWidget);
    expect(
      find.text(
        'No active teaching assignments are available.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('dashboard-students')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('student-search')), findsOneWidget);
    expect(find.byKey(const Key('student-add')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('management-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Departments'), findsOneWidget);
    await tester.tap(find.text('Students').last);
    await tester.pumpAndSettle();
    expect(find.text('Students'), findsOneWidget);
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
              if (options.path != '/health/') {
                return ResponseBody.fromString(
                  '[]',
                  200,
                  headers: {
                    Headers.contentTypeHeader: ['application/json'],
                  },
                );
              }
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

  testWidgets('teacher can mark and correct attendance from the dashboard', (
    tester,
  ) async {
    final records = <Map<String, Object>>[];
    var nextRecordId = 1;
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) async {
      Object body;
      switch (options.path) {
        case '/health/':
          body = {'status': 'healthy', 'application': 'AttendAlert'};
        case '/assignments/teaching/':
          body = [
            {'id': 9, 'class_section': 3, 'subject': 5},
          ];
        case '/academics/classes/':
          body = [
            {'id': 3, 'name': 'BSc Computer Science', 'section': 'A'},
          ];
        case '/academics/subjects/':
          body = [
            {'id': 5, 'code': 'CS101', 'name': 'Programming'},
          ];
        case '/people/students/':
          body = [
            {
              'id': 11,
              'student_id': 'STU-11',
              'roll_number': '01',
              'full_name': 'A Student',
              'is_active': true,
            },
          ];
        case '/attendance/records/':
          body = records;
        case '/attendance/records/batch/':
          final payload = options.data as Map<String, dynamic>;
          for (final entry in payload['records'] as List<dynamic>) {
            records.add({
              'id': nextRecordId++,
              'student': entry['student'] as int,
              'status': entry['status'] as String,
            });
          }
          body = records;
        case '/attendance/records/1/':
          final payload = options.data as Map<String, dynamic>;
          records.first['status'] = payload['status'] as String;
          body = records.first;
        case '/attendance/analytics/shortages/':
          body = {'threshold': '75', 'shortages': <Object>[]};
        case '/dashboard/summary/':
          body = {
            'role': 'teacher',
            'counts': {
              'students': 1,
              'teachers': 1,
              'classes': 1,
              'subjects': 1,
              'departments': 1,
            },
            'today': {
              'present': 1,
              'late': 0,
              'absent': 0,
              'attendance_percentage': '100.00',
            },
            'shortage_count': 2,
            'recent_activity': <Object>[],
            'monthly_activity': [
              {
                'month': '2026-09',
                'present': 4,
                'late': 1,
                'absent': 1,
                'excused': 0,
                'eligible_sessions': 6,
                'attended_sessions': 5,
                'attendance_percentage': '83.33',
              },
            ],
          };
        case '/auth/profile/':
          body = {
            'id': '00000000-0000-0000-0000-000000000002',
            'email': 'teacher@example.com',
            'full_name': 'Teacher',
            'role': 'teacher',
          };
        default:
          throw StateError('Unexpected API route: ${options.path}');
      }
      return ResponseBody.fromString(
        jsonEncode(body),
        options.path == '/attendance/records/1/' ? 200 : 201,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthenticatedAuthController.new),
          apiClientProvider.overrideWith((ref) => dio),
        ],
        child: const AttendAlertApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BSc Computer Science A · CS101'), findsOneWidget);
    expect(find.byKey(const Key('management-menu')), findsNothing);
    expect(find.byKey(const Key('staff-tools-menu')), findsOneWidget);
    await tester.tap(find.byKey(const Key('staff-tools-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Parent SMS history'), findsOneWidget);
    expect(find.text('Attendance reports'), findsOneWidget);
    await tester.tapAt(const Offset(10, 100));
    await tester.pumpAndSettle();
    expect(find.text('Your classes'), findsOneWidget);
    expect(find.text('Today: 100.00 attendance'), findsOneWidget);
    expect(find.text('Attendance trend · 12 months'), findsOneWidget);
    expect(find.text('Sep'), findsOneWidget);
    expect(find.text('Shortages'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(find.text('A Student'), findsOneWidget);
    final today = DateTime.now();
    final dateKey =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    final statusField = find.byKey(Key('attendance-status-11-$dateKey'));
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(statusField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Present').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('attendance-save')));
    await tester.pumpAndSettle();

    expect(records.single['status'], 'present');
    expect(find.text('Attendance saved.'), findsOneWidget);
    expect(find.text('No students are below the attendance threshold.'), findsOneWidget);

    await tester.ensureVisible(statusField);
    await tester.tap(statusField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Late').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('attendance-save')));
    await tester.pumpAndSettle();

    expect(records.single['status'], 'late');
  });
}
