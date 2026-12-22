import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/core/network/api_client.dart';
import 'package:attend_alert/features/academics/term_management_screen.dart';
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
    options.method == 'POST' ? 201 : 200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  testWidgets('HOD can create an academic year with a valid date range', (
    tester,
  ) async {
    Map<String, dynamic>? created;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) {
      if (options.path == '/academics/academic-years/') {
        if (options.method == 'POST') {
          created = options.data as Map<String, dynamic>;
          return {'id': 12, ...created!};
        }
        return created == null ? <Object>[] : [created!];
      }
      if (options.path == '/academics/semesters/') return <Object>[];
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
        child: const MaterialApp(home: TermManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('term-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '2026-27');
    await tester.enterText(find.byType(TextFormField).at(1), '2026-08-01');
    await tester.enterText(find.byType(TextFormField).at(2), '2027-05-31');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(created?['name'], '2026-27');
    expect(created?['start_date'], '2026-08-01');
    expect(created?['end_date'], '2027-05-31');
    expect(find.text('2026-27'), findsOneWidget);
  });

  testWidgets('teacher does not get academic calendar write controls', (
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
        child: const MaterialApp(home: TermManagementScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('term-add')), findsNothing);
    expect(
      find.text('Academic calendar management is for HOD users.'),
      findsOneWidget,
    );
  });
}
