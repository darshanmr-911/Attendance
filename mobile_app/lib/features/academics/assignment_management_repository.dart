import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final assignmentManagementRepositoryProvider =
    Provider<AssignmentManagementRepository>((ref) {
      return AssignmentManagementRepository(ref.watch(apiClientProvider));
    });

final managedTeachingAssignmentsProvider =
    FutureProvider.autoDispose<List<ManagedTeachingAssignment>>((ref) {
      return ref.watch(assignmentManagementRepositoryProvider).getAssignments();
    });

class ManagedTeachingAssignment {
  const ManagedTeachingAssignment({
    required this.id,
    required this.teacherId,
    required this.classId,
    required this.subjectId,
    required this.isActive,
  });

  final int id;
  final int teacherId;
  final int classId;
  final int subjectId;
  final bool isActive;

  factory ManagedTeachingAssignment.fromJson(Map<String, dynamic> json) =>
      ManagedTeachingAssignment(
        id: _asInt(json['id']),
        teacherId: _asInt(json['teacher']),
        classId: _asInt(json['class_section']),
        subjectId: _asInt(json['subject']),
        isActive: json['is_active'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
    'teacher': teacherId,
    'class_section': classId,
    'subject': subjectId,
    'is_active': isActive,
  };
}

class AssignmentManagementRepository {
  AssignmentManagementRepository(this._dio);

  final Dio _dio;

  Future<List<ManagedTeachingAssignment>> getAssignments() async {
    try {
      final response = await _dio.get<Object?>('/assignments/teaching/');
      return [
        for (final item in _asList(response.data))
          ManagedTeachingAssignment.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> saveAssignment(
    ManagedTeachingAssignment assignment, {
    required bool create,
  }) async {
    try {
      if (create) {
        await _dio.post<void>(
          '/assignments/teaching/',
          data: assignment.toJson(),
        );
      } else {
        await _dio.patch<void>(
          '/assignments/teaching/${assignment.id}/',
          data: assignment.toJson(),
        );
      }
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

List<Map<String, dynamic>> _asList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map<String, dynamic>) item,
  ];
}
