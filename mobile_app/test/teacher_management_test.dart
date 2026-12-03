import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/authentication/data/auth_repository.dart';
import 'package:attend_alert/features/people/teacher_management_screen.dart';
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
  ) async {
    final response = await handler(options);
    return ResponseBody.fromString(
      jsonEncode(response),
      options.method == 'POST' ? 201 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  testWidgets(
    'HOD can create a teacher account with a department and password',
    (tester) async {
      Map<String, dynamic>? createdTeacher;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
      dio.httpClientAdapter = _MockAdapter((options) {
        if (options.path == '/people/teachers/' && options.method == 'POST') {
          createdTeacher = options.data as Map<String, dynamic>;
          return {
            'id': 1,
            'email': createdTeacher!['email'],
            'full_name': createdTeacher!['full_name'],
            'department': createdTeacher!['department'],
            'employee_id': createdTeacher!['employee_id'],
            'phone': '',
            'is_active': true,
          };
        }
        if (options.path == '/people/teachers/') return <Object>[];
        if (options.path == '/academics/departments/') {
          return [
            {'id': 4, 'name': 'Computer Science', 'code': 'CSE'},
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
          child: const MaterialApp(home: TeacherManagementScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('teacher-add')), findsOneWidget);
      await tester.tap(find.byKey(const Key('teacher-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'New Teacher');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'new.teacher@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(2), 'EMP-1');
      await tester.enterText(
        find.byType(TextFormField).at(4),
        'Strong-Password-483!',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(createdTeacher?['department'], 4);
      expect(createdTeacher?['email'], 'new.teacher@example.com');
      expect(createdTeacher?['password'], 'Strong-Password-483!');
    },
  );

  testWidgets('teacher does not get HOD teacher write controls', (
    tester,
  ) async {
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
        child: const MaterialApp(home: TeacherManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('teacher-add')), findsNothing);
    expect(
      find.text('Teacher management is available to HOD users.'),
      findsOneWidget,
    );
  });
}
