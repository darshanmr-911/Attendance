import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:attend_alert/features/attendance/data/attendance_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final FutureOr<Object> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final value = await handler(options);
    return ResponseBody.fromString(
      jsonEncode(value),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  test('joins teaching assignments with class and subject labels', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    final adapter = _MockAdapter((options) => switch (options.path) {
      '/assignments/teaching/' => [
        {'id': 9, 'class_section': 3, 'subject': 5},
      ],
      '/academics/classes/' => [
        {'id': 3, 'name': 'BSc Computer Science', 'section': 'A'},
      ],
      '/academics/subjects/' => [
        {'id': 5, 'code': 'CS101', 'name': 'Programming'},
      ],
      _ => <Object>[],
    });
    dio.httpClientAdapter = adapter;

    final assignments = await AttendanceRepository(dio).getAssignments();

    expect(assignments, hasLength(1));
    expect(assignments.single.label, 'BSc Computer Science A · CS101');
    expect(adapter.requests, hasLength(3));
  });

  test('joins roster students with attendance already recorded for the date', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    final adapter = _MockAdapter((options) {
      if (options.path == '/people/students/') {
        expect(options.queryParameters['class_section'], 3);
        expect(options.queryParameters['subject'], 5);
        return [
          {
            'id': 11,
            'student_id': 'STU-11',
            'roll_number': '01',
            'full_name': 'A Student',
            'is_active': true,
          },
          {
            'id': 12,
            'student_id': 'STU-12',
            'roll_number': '02',
            'full_name': 'Inactive Student',
            'is_active': false,
          },
        ];
      }
      expect(options.queryParameters['date'], '2026-09-15');
      return [
        {'id': 27, 'student': 11, 'status': 'late'},
      ];
    });
    dio.httpClientAdapter = adapter;
    final query = AttendanceRosterQuery(
      assignmentId: 9,
      classSectionId: 3,
      subjectId: 5,
      date: DateTime(2026, 9, 15),
    );

    final roster = await AttendanceRepository(dio).getRoster(query);

    expect(roster, hasLength(1));
    expect(roster.single.attendanceRecordId, 27);
    expect(roster.single.status, 'late');
  });

  test('submits new rows as a batch and updates existing rows individually', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    final adapter = _MockAdapter((options) => {});
    dio.httpClientAdapter = adapter;
    final query = AttendanceRosterQuery(
      assignmentId: 9,
      classSectionId: 3,
      subjectId: 5,
      date: DateTime(2026, 9, 15),
    );
    const roster = [
      AttendanceStudent(
        id: 11,
        studentId: 'STU-11',
        rollNumber: '01',
        fullName: 'A Student',
        isActive: true,
      ),
      AttendanceStudent(
        id: 12,
        studentId: 'STU-12',
        rollNumber: '02',
        fullName: 'B Student',
        isActive: true,
        attendanceRecordId: 28,
        status: 'present',
      ),
    ];

    await AttendanceRepository(dio).saveAttendance(
      query: query,
      roster: roster,
      statuses: {11: 'absent', 12: 'late'},
    );

    final batch = adapter.requests.singleWhere((item) => item.method == 'POST');
    expect(batch.path, '/attendance/records/batch/');
    final payload = batch.data as Map<String, dynamic>;
    expect(payload['assignment'], 9);
    expect((payload['records'] as List).single['student'], 11);
    final update = adapter.requests.singleWhere((item) => item.method == 'PATCH');
    expect(update.path, '/attendance/records/28/');
    expect(update.data, {'status': 'late'});
  });
}
