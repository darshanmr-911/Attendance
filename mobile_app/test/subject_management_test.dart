import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/academics/subject_management_screen.dart';
import 'package:attend_alert/features/authentication/data/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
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
    options.method == 'POST' ? 201 : 200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  testWidgets('HOD can create a subject linked to department and semester', (
    tester,
  ) async {
    Map<String, dynamic>? created;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      switch (options.path) {
        case '/academics/subjects/':
          if (options.method == 'POST') {
            created = options.data as Map<String, dynamic>;
            return {'id': 13, ...created!};
          }
          return created == null ? <Object>[] : [created!];
        case '/academics/departments/':
          return [
            {'id': 4, 'name': 'Computer Science', 'code': 'CSE'},
          ];
        case '/academics/semesters/':
          return [
            {
              'id': 7,
              'academic_year': 3,
              'number': 1,
              'name': 'Semester 1',
              'start_date': '2026-08-01',
              'end_date': '2026-12-20',
            },
          ];
      }
      throw StateError('Unexpected route: ${options.path}');
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWith((ref) => dio),
          authenticatedProfileProvider.overrideWith(
            (ref) async => const AuthenticatedProfile(
              id: 'hod-id',
              email: 'hod@example.com',
              fullName: 'HOD',
              role: 'hod',
            ),
          ),
        ],
        child: const MaterialApp(home: SubjectManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('subject-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'cs101');
    await tester.enterText(find.byType(TextFormField).at(1), 'Programming');
    await tester.enterText(find.byType(TextFormField).at(2), '4');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(created?['department'], 4);
    expect(created?['semester'], 7);
    expect(created?['code'], 'CS101');
    expect(created?['name'], 'Programming');
    expect(created?['credits'], 4);
  });

  testWidgets('teacher does not get subject write controls', (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) => <Object>[]);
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
        child: const MaterialApp(home: SubjectManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('subject-add')), findsNothing);
    expect(
      find.text('Subject management is available to HOD users.'),
      findsOneWidget,
    );
  });
}
