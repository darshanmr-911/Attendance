import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/attendance/presentation/attendance_audit_screen.dart';
import 'package:attend_alert/features/authentication/data/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final FutureOr<Object> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(await handler(options)),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  testWidgets(
    'HOD can review attendance changes and their before/after status',
    (tester) async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
      dio.httpClientAdapter = _MockAdapter((options) {
        expect(options.path, '/attendance/audit/');
        return {
          'count': 1,
          'next': null,
          'previous': null,
          'results': [
            {
              'id': 30,
              'attendance_record': 11,
              'assignment': 9,
              'actor': 'hod-id',
              'actor_name': 'Taylor HOD',
              'action': 'updated',
              'old_values': {
                'student_name': 'Student One',
                'class_name': 'Computer Science',
                'section': 'A',
                'subject_name': 'Programming',
                'date': '2026-09-15',
                'status': 'present',
              },
              'new_values': {
                'student_name': 'Student One',
                'class_name': 'Computer Science',
                'section': 'A',
                'subject_name': 'Programming',
                'date': '2026-09-15',
                'status': 'late',
              },
              'created_at': '2026-09-15T10:30:00Z',
            },
          ],
        };
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWith((ref) => dio),
            authenticatedProfileProvider.overrideWith(
              (ref) async => const AuthenticatedProfile(
                id: 'hod-id',
                email: 'hod@example.com',
                fullName: 'Taylor HOD',
                role: 'hod',
              ),
            ),
          ],
          child: const MaterialApp(home: AttendanceAuditScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Student One · Changed present to late'),
        findsOneWidget,
      );
      expect(find.textContaining('Computer Science A'), findsOneWidget);
      expect(find.textContaining('By Taylor HOD'), findsOneWidget);
    },
  );

  testWidgets('teachers can review their own attendance history', (
    tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter(
      (options) => {
        'count': 0,
        'next': null,
        'previous': null,
        'results': <Object>[],
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWith((ref) => dio),
          authenticatedProfileProvider.overrideWith(
            (ref) async => const AuthenticatedProfile(
              id: 'teacher-id',
              email: 'teacher@example.com',
              fullName: 'Teacher',
              role: 'teacher',
            ),
          ),
        ],
        child: const MaterialApp(home: AttendanceAuditScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Attendance history'), findsOneWidget);
    expect(
      find.text('No attendance changes have been recorded.'),
      findsOneWidget,
    );
  });
}
