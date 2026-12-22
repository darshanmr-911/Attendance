import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/academics/class_management_screen.dart';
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
  testWidgets('HOD can create a class section linked to an academic term', (
    tester,
  ) async {
    Map<String, dynamic>? createdClass;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      switch (options.path) {
        case '/academics/classes/':
          if (options.method == 'POST') {
            createdClass = options.data as Map<String, dynamic>;
            return {'id': 8, ...createdClass!};
          }
          return createdClass == null
              ? <Object>[]
              : [
                  {'id': 8, ...createdClass!},
                ];
        case '/academics/departments/':
          return [
            {'id': 2, 'name': 'Computer Science', 'code': 'CSE'},
          ];
        case '/academics/academic-years/':
          return [
            {'id': 3, 'name': '2026-27'},
          ];
        case '/academics/semesters/':
          return [
            {'id': 5, 'academic_year': 3, 'name': 'Semester 1'},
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
        child: const MaterialApp(home: ClassManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('class-add')), findsOneWidget);
    await tester.tap(find.byKey(const Key('class-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'BSc Computer Science',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'A');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(createdClass?['department'], 2);
    expect(createdClass?['academic_year'], 3);
    expect(createdClass?['semester'], 5);
    expect(createdClass?['name'], 'BSc Computer Science');
    expect(find.text('BSc Computer Science A'), findsOneWidget);
  });

  testWidgets('teacher does not get class write controls', (tester) async {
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
        child: const MaterialApp(home: ClassManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('class-add')), findsNothing);
    expect(
      find.text('Class management is available to HOD users.'),
      findsOneWidget,
    );
  });
}
