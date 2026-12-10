import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/authentication/data/auth_repository.dart';
import 'package:attend_alert/features/people/student_management_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final FutureOr<Object> Function(RequestOptions options) handler;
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
  testWidgets('HOD can search students and add a student to a class', (
    tester,
  ) async {
    Map<String, dynamic>? createdStudent;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    final adapter = _MockAdapter((options) {
      if (options.path == '/people/students/' && options.method == 'POST') {
        createdStudent = options.data as Map<String, dynamic>;
        return createdStudent!;
      }
      if (options.path == '/people/students/') {
        return createdStudent == null
            ? <Object>[]
            : [
                {'id': 1, ...createdStudent!},
              ];
      }
      if (options.path == '/academics/classes/') {
        return [
          {
            'id': 7,
            'department': 3,
            'academic_year': 4,
            'semester': 5,
            'name': 'BSc Computer Science',
            'section': 'A',
          },
        ];
      }
      if (options.path == '/academics/departments/') {
        return [
          {'id': 3, 'code': 'CSE', 'name': 'Computer Science'},
        ];
      }
      if (options.path == '/academics/academic-years/') {
        return [
          {'id': 4, 'name': '2026-27'},
        ];
      }
      if (options.path == '/academics/semesters/') {
        return [
          {'id': 5, 'name': 'Semester 1'},
        ];
      }
      throw StateError('Unexpected route: ${options.path}');
    });
    dio.httpClientAdapter = adapter;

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
        child: const MaterialApp(home: StudentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Students'), findsOneWidget);
    expect(find.byKey(const Key('student-add')), findsOneWidget);
    await tester.tap(find.byKey(const Key('student-add')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'STU-1');
    await tester.enterText(find.byType(TextFormField).at(1), '01');
    await tester.enterText(find.byType(TextFormField).at(2), 'Ada Student');
    await tester.enterText(find.byType(TextFormField).at(4), '+919876543210');
    await tester.enterText(find.byType(TextFormField).at(5), 'Parent Student');
    await tester.enterText(find.byType(TextFormField).at(6), '+919123456789');
    expect(
      find.text('CSE · 2026-27 · Semester 1 · BSc Computer Science A'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save Student'));
    await tester.pumpAndSettle();

    expect(createdStudent?['student_id'], 'STU-1');
    expect(createdStudent?['class_section'], 7);
    expect(createdStudent?['full_name'], 'Ada Student');
    expect(createdStudent?['phone'], '+919876543210');
    expect(createdStudent?['guardian_name'], 'Parent Student');
    expect(createdStudent?['guardian_phone'], '+919123456789');
    expect(find.text('Ada Student'), findsOneWidget);
    expect(find.text('Student saved.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('student-search')), 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No students match this search.'), findsOneWidget);
  });

  testWidgets('HOD can deactivate a student from the edit form', (
    tester,
  ) async {
    Map<String, dynamic>? patchBody;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      if (options.path == '/people/students/2/' && options.method == 'PATCH') {
        patchBody = options.data as Map<String, dynamic>;
        return patchBody!;
      }
      if (options.path == '/people/students/') {
        return [
          {
            'id': 2,
            'student_id': 'STU-2',
            'class_section': 7,
            'roll_number': '02',
            'full_name': 'Grace Student',
            'email': '',
            'phone': '+919876543210',
            'guardian_name': 'Parent Grace',
            'guardian_phone': '+919123456789',
            'is_active': true,
          },
        ];
      }
      if (options.path == '/academics/classes/') {
        return [
          {'id': 7, 'name': 'BSc Computer Science', 'section': 'A'},
        ];
      }
      if (options.path == '/academics/departments/' ||
          options.path == '/academics/academic-years/' ||
          options.path == '/academics/semesters/') {
        return <Object>[];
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
        child: const MaterialApp(home: StudentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('student-2')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.tap(find.text('Save Student'));
    await tester.pumpAndSettle();

    expect(patchBody?['is_active'], isFalse);
  });

  testWidgets(
    'student details show guardian contact and confirm removal safely',
    (tester) async {
      var deleteRequested = false;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
      dio.httpClientAdapter = _MockAdapter((options) {
        if (options.path == '/people/students/3/' &&
            options.method == 'DELETE') {
          deleteRequested = true;
          return <String, Object>{};
        }
        if (options.path == '/people/students/') {
          return [
            {
              'id': 3,
              'student_id': 'STU-3',
              'class_section': 7,
              'roll_number': '03',
              'full_name': 'Lin Student',
              'email': 'lin@example.com',
              'phone': '+919876543210',
              'guardian_name': 'Parent Lin',
              'guardian_phone': '+919123456789',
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
          child: const MaterialApp(home: StudentManagementScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('student-details-3')));
      await tester.pumpAndSettle();
      expect(find.text('Guardian: Parent Lin'), findsOneWidget);
      expect(find.text('Guardian phone: +919123456789'), findsOneWidget);
      await tester.tap(find.byKey(const Key('student-delete')));
      await tester.pumpAndSettle();
      expect(find.text('Delete student?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deleteRequested, isFalse);

      await tester.tap(find.byKey(const Key('student-details-3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('student-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-student-delete')));
      await tester.pumpAndSettle();
      expect(deleteRequested, isTrue);
      expect(
        find.text('Student removed. Attendance history was preserved.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('assigned teacher can manage students', (tester) async {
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
        child: const MaterialApp(home: StudentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('student-add')), findsOneWidget);
    expect(find.text('No students match this search.'), findsOneWidget);
  });
}
