import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/academics/department_management_screen.dart';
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
  testWidgets('HOD can edit their department but cannot create departments', (
    tester,
  ) async {
    Map<String, dynamic> department = {
      'id': 1,
      'name': 'Computer Science',
      'code': 'CSE',
      'description': 'Original description',
      'is_active': true,
    };
    Map<String, dynamic>? updatedDepartment;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      if (options.path == '/academics/departments/1/' &&
          options.method == 'PATCH') {
        updatedDepartment = options.data as Map<String, dynamic>;
        department = {...department, ...updatedDepartment!};
        return department;
      }
      if (options.path == '/academics/departments/') {
        return [department];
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
        child: const MaterialApp(home: DepartmentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('department-add')), findsNothing);
    await tester.tap(find.byKey(const Key('department-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'Updated computing department',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(updatedDepartment?['description'], 'Updated computing department');
    expect(updatedDepartment?['name'], 'Computer Science');
    expect(updatedDepartment?['code'], 'CSE');
    expect(find.text('Computer Science'), findsOneWidget);
  });

  testWidgets('teacher does not get department write controls', (tester) async {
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
        child: const MaterialApp(home: DepartmentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('department-add')), findsNothing);
    expect(
      find.text('Department management is available to HOD users.'),
      findsOneWidget,
    );
  });
}
