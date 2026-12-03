import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  return AttendanceRepository(ref.watch(apiClientProvider));
});

final teachingAssignmentsProvider = FutureProvider.autoDispose<List<TeachingAssignment>>(
  (ref) => ref.watch(attendanceRepositoryProvider).getAssignments(),
);

final attendanceRosterProvider = FutureProvider.autoDispose
    .family<List<AttendanceStudent>, AttendanceRosterQuery>(
      (ref, query) => ref.watch(attendanceRepositoryProvider).getRoster(query),
    );

final shortageListProvider = FutureProvider.autoDispose
    .family<List<AttendanceShortage>, int>(
      (ref, assignmentId) => ref
          .watch(attendanceRepositoryProvider)
          .getShortages(assignmentId),
    );

class AttendanceRosterQuery {
  const AttendanceRosterQuery({
    required this.assignmentId,
    required this.classSectionId,
    required this.subjectId,
    required this.date,
  });

  final int assignmentId;
  final int classSectionId;
  final int subjectId;
  final DateTime date;

  String get dateParameter =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is AttendanceRosterQuery &&
      other.assignmentId == assignmentId &&
      other.classSectionId == classSectionId &&
      other.subjectId == subjectId &&
      other.dateParameter == dateParameter;

  @override
  int get hashCode => Object.hash(assignmentId, classSectionId, subjectId, dateParameter);
}

class TeachingAssignment {
  const TeachingAssignment({
    required this.id,
    required this.classSectionId,
    required this.className,
    required this.section,
    required this.subjectId,
    required this.subjectCode,
    required this.subjectName,
  });

  final int id;
  final int classSectionId;
  final String className;
  final String section;
  final int subjectId;
  final String subjectCode;
  final String subjectName;

  String get label => '$className $section · $subjectCode';
}

class AttendanceStudent {
  const AttendanceStudent({
    required this.id,
    required this.studentId,
    required this.rollNumber,
    required this.fullName,
    required this.isActive,
    this.attendanceRecordId,
    this.status,
  });

  final int id;
  final String studentId;
  final String rollNumber;
  final String fullName;
  final bool isActive;
  final int? attendanceRecordId;
  final String? status;
}

class AttendanceShortage {
  const AttendanceShortage({
    required this.studentName,
    required this.studentId,
    required this.rollNumber,
    required this.subjectName,
    required this.percentage,
    required this.attendedSessions,
    required this.eligibleSessions,
  });

  final String studentName;
  final String studentId;
  final String rollNumber;
  final String subjectName;
  final String percentage;
  final int attendedSessions;
  final int eligibleSessions;
}

class AttendanceRepository {
  AttendanceRepository(this._dio);

  final Dio _dio;

  Future<List<TeachingAssignment>> getAssignments() async {
    final responses = await Future.wait([
      _dio.get<Object?>('/assignments/teaching/'),
      _dio.get<Object?>('/academics/classes/'),
      _dio.get<Object?>('/academics/subjects/'),
    ]);
    final classes = {
      for (final item in _asList(responses[1].data)) _asInt(item['id']): item,
    };
    final subjects = {
      for (final item in _asList(responses[2].data)) _asInt(item['id']): item,
    };
    return [
      for (final assignment in _asList(responses[0].data))
        if (classes[_asInt(assignment['class_section'])] != null &&
            subjects[_asInt(assignment['subject'])] != null)
          TeachingAssignment(
            id: _asInt(assignment['id']),
            classSectionId: _asInt(assignment['class_section']),
            className: classes[_asInt(assignment['class_section'])]!['name'] as String,
            section: classes[_asInt(assignment['class_section'])]!['section'] as String,
            subjectId: _asInt(assignment['subject']),
            subjectCode: subjects[_asInt(assignment['subject'])]!['code'] as String,
            subjectName: subjects[_asInt(assignment['subject'])]!['name'] as String,
          ),
    ];
  }

  Future<List<AttendanceStudent>> getRoster(AttendanceRosterQuery query) async {
    final responses = await Future.wait([
      _dio.get<Object?>(
        '/people/students/',
        queryParameters: {
          'class_section': query.classSectionId,
          'subject': query.subjectId,
        },
      ),
      _dio.get<Object?>(
        '/attendance/records/',
        queryParameters: {
          'assignment': query.assignmentId,
          'date': query.dateParameter,
        },
      ),
    ]);
    final records = {
      for (final record in _asList(responses[1].data))
        _asInt(record['student']): record,
    };
    return [
      for (final student in _asList(responses[0].data))
        if (student['is_active'] as bool? ?? true)
          AttendanceStudent(
            id: _asInt(student['id']),
            studentId: student['student_id'] as String? ?? '',
            rollNumber: student['roll_number'] as String? ?? '',
            fullName: student['full_name'] as String? ?? 'Student',
            isActive: student['is_active'] as bool? ?? true,
            attendanceRecordId: records[_asInt(student['id'])] == null
                ? null
                : _asInt(records[_asInt(student['id'])]!['id']),
            status: records[_asInt(student['id'])]?['status'] as String?,
          ),
    ];
  }

  Future<void> saveAttendance({
    required AttendanceRosterQuery query,
    required List<AttendanceStudent> roster,
    required Map<int, String> statuses,
  }) async {
    final newRecords = <Map<String, Object>>[];
    final edits = <Future<Response<Object?>>>[];
    for (final student in roster) {
      final status = statuses[student.id];
      if (status == null || status == student.status) continue;
      if (student.attendanceRecordId == null) {
        newRecords.add({'student': student.id, 'status': status});
      } else {
        edits.add(
          _dio.patch<Object?>(
            '/attendance/records/${student.attendanceRecordId}/',
            data: {'status': status},
          ),
        );
      }
    }
    if (newRecords.isNotEmpty) {
      await _dio.post<Object?>(
        '/attendance/records/batch/',
        data: {
          'assignment': query.assignmentId,
          'date': query.dateParameter,
          'records': newRecords,
        },
      );
    }
    await Future.wait(edits);
  }

  Future<List<AttendanceShortage>> getShortages(int assignmentId) async {
    final response = await _dio.get<Object?>(
      '/attendance/analytics/shortages/',
      queryParameters: {'assignment': assignmentId},
    );
    final data = response.data;
    if (data is! Map<String, dynamic>) return const [];
    final shortages = data['shortages'];
    if (shortages is! List) return const [];
    return [
      for (final item in shortages.whereType<Map<String, dynamic>>())
        AttendanceShortage(
          studentName: (item['student'] as Map<String, dynamic>)['full_name'] as String? ?? '',
          studentId: (item['student'] as Map<String, dynamic>)['student_id'] as String? ?? '',
          rollNumber: (item['student'] as Map<String, dynamic>)['roll_number'] as String? ?? '',
          subjectName: (item['subject'] as Map<String, dynamic>)['name'] as String? ?? '',
          percentage: item['attendance_percentage']?.toString() ?? '0',
          attendedSessions: _asInt(item['attended_sessions']),
          eligibleSessions: _asInt(item['eligible_sessions']),
        ),
    ];
  }

  List<Map<String, dynamic>> _asList(Object? data) {
    final values = data is Map<String, dynamic> ? data['results'] : data;
    if (values is! List) return const [];
    return values.whereType<Map<String, dynamic>>().toList();
  }

  int _asInt(Object? value) => value is int ? value : int.parse(value.toString());
}
