import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/authentication/data/auth_repository.dart';
import 'package:attend_alert/features/academics/academic_setup_screen.dart';
import 'package:attend_alert/features/people/student_management_screen.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
  testWidgets('student registration offers setup when no active class exists', (
    tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      if (options.path == '/people/students/' ||
          options.path == '/academics/classes/' ||
          options.path == '/academics/departments/' ||
          options.path == '/academics/academic-years/' ||
          options.path == '/academics/semesters/') {
        return <Object>[];
      }
      throw StateError('Unexpected route: ${options.path}');
    });
    final router = GoRouter(
      initialLocation: '/students/add',
      routes: [
        GoRoute(
          path: '/students/add',
          builder: (context, state) =>
              const StudentManagementScreen(startInCreateMode: true),
        ),
        GoRoute(
          path: '/setup',
          builder: (context, state) => const AcademicSetupScreen(),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWith((ref) => dio)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No active class yet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('student-setup-classes')));
    await tester.pumpAndSettle();

    expect(find.text('Class setup'), findsOneWidget);
    expect(find.text('Academic year and semester'), findsOneWidget);
  });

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
    await tester.ensureVisible(find.byType(Switch));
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
      var isActive = true;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
      dio.httpClientAdapter = _MockAdapter((options) {
        if (options.path == '/people/students/3/' &&
            options.method == 'DELETE') {
          deleteRequested = true;
          isActive = false;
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
              'is_active': isActive,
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
      expect(find.byKey(const Key('student-3')), findsNothing);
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
    expect(
      find.text(
        'No students registered yet. Tap "Add student" to register one.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'supports adding, validating, and removing multiple guardians and displays API errors',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map<String, dynamic>? submittedPayload;
      var failNextCreate = true;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
      final adapter = _MockAdapter((options) {
        if (options.path == '/people/students/' && options.method == 'POST') {
          if (failNextCreate) {
            failNextCreate = false;
            throw DioException(
              requestOptions: options,
              response: Response(
                requestOptions: options,
                statusCode: 400,
                data: {
                  'student_id': [
                    'A student with this USN / register number already exists.',
                  ],
                },
              ),
            );
          }
          submittedPayload = options.data as Map<String, dynamic>;
          return {'id': 42, ...submittedPayload!};
        }
        if (options.path == '/people/students/') {
          return submittedPayload == null
              ? <Object>[]
              : [
                  {'id': 42, ...submittedPayload!},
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
              'is_active': true,
            },
          ];
        }
        if (options.path == '/academics/departments/' ||
            options.path == '/academics/academic-years/' ||
            options.path == '/academics/semesters/') {
          return <Object>[];
        }
        throw StateError('Unexpected route: ${options.path}');
      });
      dio.httpClientAdapter = adapter;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiClientProvider.overrideWith((ref) => dio)],
          child: const MaterialApp(home: StudentManagementScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('student-add')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), '1RV26CS042');
      await tester.enterText(find.byType(TextFormField).at(1), '42');
      await tester.enterText(find.byType(TextFormField).at(2), 'Kavya Rao');
      await tester.enterText(find.byType(TextFormField).at(3), 'bad-email');
      await tester.enterText(
        find.byType(TextFormField).at(4),
        '+91 98765 00001',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-name-0')),
        'Mother Rao',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-phone-0')),
        '+91 98765 00011',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-relationship-0')),
        'Mother',
      );

      // Add 2nd and 3rd guardians
      await tester.ensureVisible(find.byKey(const Key('add-guardian')));
      await tester.tap(find.byKey(const Key('add-guardian')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('add-guardian')));
      await tester.tap(find.byKey(const Key('add-guardian')));
      await tester.pumpAndSettle();

      // Enter duplicate phone on 2nd guardian to verify client validation
      await tester.enterText(
        find.byKey(const Key('guardian-name-1')),
        'Father Rao',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-phone-1')),
        '+91-98765-00011',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-relationship-1')),
        'Father',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-name-2')),
        'Temp Guardian',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-phone-2')),
        '+919876500099',
      );

      await tester.tap(find.text('Save Student'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(
        find.text('Each guardian must have a distinct phone number'),
        findsOneWidget,
      );

      // Fix email & duplicate phone, remove 3rd temporary guardian, then add real 3rd guardian
      await tester.enterText(
        find.byType(TextFormField).at(3),
        'kavya@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-phone-1')),
        '+91 98765 00012',
      );
      await tester.ensureVisible(find.byKey(const Key('remove-guardian-2')));
      await tester.tap(find.byKey(const Key('remove-guardian-2')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('add-guardian')));
      await tester.tap(find.byKey(const Key('add-guardian')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('guardian-name-2')),
        'Uncle Rao',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-phone-2')),
        '+91 98765 00013',
      );
      await tester.enterText(
        find.byKey(const Key('guardian-relationship-2')),
        'Guardian',
      );

      // First submit returns 400 API error -> shown inline inside dialog
      await tester.tap(find.text('Save Student'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('student-form-error')), findsOneWidget);
      expect(
        find.textContaining(
          'A student with this USN / register number already exists.',
        ),
        findsWidgets,
      );

      // Retry submit succeeds
      await tester.tap(find.text('Save Student'));
      await tester.pumpAndSettle();

      final guardians = submittedPayload?['guardians'] as List<dynamic>?;
      expect(guardians, hasLength(3));
      expect(submittedPayload?['guardian_name'], 'Mother Rao');
      expect(submittedPayload?['guardian_phone'], '+919876500011');
      expect(submittedPayload?['additional_guardian_phone'], '+919876500012');
      expect(find.textContaining('3 guardians'), findsOneWidget);

      // Student details shows all 3 guardians
      await tester.tap(find.byKey(const Key('student-details-42')));
      await tester.pumpAndSettle();
      expect(find.text('Guardian: Mother Rao'), findsOneWidget);
      expect(
        find.text('Guardian 2 (Father): Father Rao · +919876500012'),
        findsOneWidget,
      );
      expect(
        find.text('Guardian 3 (Guardian): Uncle Rao · +919876500013'),
        findsOneWidget,
      );
    },
  );

  testWidgets('searches students by name or registration number and clears', (
    tester,
  ) async {
    final seenSearchParams = <String?>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      if (options.path == '/people/students/') {
        seenSearchParams.add(options.queryParameters['search'] as String?);
        return [
          {
            'id': 1,
            'student_id': '1RV26CS001',
            'class_section': 7,
            'roll_number': '01',
            'full_name': 'Aarav Sharma',
            'email': '',
            'phone': '+919876500001',
            'guardian_name': 'Parent Sharma',
            'guardian_phone': '+919876500002',
            'is_active': true,
          },
          {
            'id': 2,
            'student_id': '1RV26CS002',
            'class_section': 7,
            'roll_number': '02',
            'full_name': 'Diya Nair',
            'email': '',
            'phone': '+919876500003',
            'guardian_name': 'Parent Nair',
            'guardian_phone': '+919876500004',
            'is_active': true,
          },
        ];
      }
      throw StateError('Unexpected route: ${options.path}');
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWith((ref) => dio)],
        child: const MaterialApp(home: StudentManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aarav Sharma'), findsOneWidget);
    expect(find.text('Diya Nair'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('student-search')), 'CS002');
    await tester.pumpAndSettle();
    expect(seenSearchParams.last, 'cs002');
    expect(find.text('Aarav Sharma'), findsNothing);
    expect(find.text('Diya Nair'), findsOneWidget);

    await tester.tap(find.byKey(const Key('student-search-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Aarav Sharma'), findsOneWidget);
    expect(find.text('Diya Nair'), findsOneWidget);
  });
}
