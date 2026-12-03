import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/academics/assignment_management_screen.dart';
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
  testWidgets('HOD can assign a teacher to a compatible class and subject', (
    tester,
  ) async {
    Map<String, dynamic>? created;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      switch (options.path) {
        case '/assignments/teaching/':
          if (options.method == 'POST') {
            created = options.data as Map<String, dynamic>;
            return {'id': 21, ...created!};
          }
          return created == null
              ? <Object>[]
              : [
                  {'id': 21, ...created!},
                ];
        case '/people/teachers/':
          return [
            {
              'id': 6,
              'email': 'teacher@example.com',
              'full_name': 'Taylor Teacher',
              'department': 4,
              'employee_id': 'T06',
              'phone': '',
              'is_active': true,
            },
          ];
        case '/academics/classes/':
          return [
            {
              'id': 8,
              'department': 4,
              'academic_year': 3,
              'semester': 7,
              'name': 'BSc Computer Science',
              'section': 'A',
              'capacity': 30,
              'is_active': true,
            },
          ];
        case '/academics/subjects/':
          return [
            {
              'id': 9,
              'department': 4,
              'semester': 7,
              'code': 'CS101',
              'name': 'Programming',
              'credits': 4,
              'is_active': true,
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
        child: const MaterialApp(home: AssignmentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assignment-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(created?['teacher'], 6);
    expect(created?['class_section'], 8);
    expect(created?['subject'], 9);
    expect(find.text('Taylor Teacher'), findsOneWidget);
  });

  testWidgets('teacher does not get assignment write controls', (tester) async {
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
        child: const MaterialApp(home: AssignmentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('assignment-add')), findsNothing);
    expect(
      find.text('Assignment management is available to HOD users.'),
      findsOneWidget,
    );
  });
}
