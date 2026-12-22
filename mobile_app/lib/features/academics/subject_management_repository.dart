import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final subjectManagementRepositoryProvider =
    Provider<SubjectManagementRepository>((ref) {
      return SubjectManagementRepository(ref.watch(apiClientProvider));
    });

final managedSubjectsProvider =
    FutureProvider.autoDispose<List<ManagedSubject>>((ref) {
      return ref.watch(subjectManagementRepositoryProvider).getSubjects();
    });

class ManagedSubject {
  const ManagedSubject({
    required this.id,
    required this.departmentId,
    required this.semesterId,
    required this.code,
    required this.name,
    required this.credits,
    required this.isActive,
  });

  final int id;
  final int departmentId;
  final int semesterId;
  final String code;
  final String name;
  final int credits;
  final bool isActive;

  factory ManagedSubject.fromJson(Map<String, dynamic> json) => ManagedSubject(
    id: _asInt(json['id']),
    departmentId: _asInt(json['department']),
    semesterId: _asInt(json['semester']),
    code: json['code'] as String? ?? '',
    name: json['name'] as String? ?? '',
    credits: _asInt(json['credits']),
    isActive: json['is_active'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'department': departmentId,
    'semester': semesterId,
    'code': code,
    'name': name,
    'credits': credits,
    'is_active': isActive,
  };
}

class SubjectClassOffering {
  const SubjectClassOffering({
    required this.id,
    required this.classSectionId,
    required this.subjectId,
    required this.isActive,
  });

  final int id;
  final int classSectionId;
  final int subjectId;
  final bool isActive;

  factory SubjectClassOffering.fromJson(Map<String, dynamic> json) =>
      SubjectClassOffering(
        id: _asInt(json['id']),
        classSectionId: _asInt(json['class_section']),
        subjectId: _asInt(json['subject']),
        isActive: json['is_active'] as bool? ?? true,
      );
}

class SubjectManagementRepository {
  SubjectManagementRepository(this._dio);

  final Dio _dio;

  Future<List<ManagedSubject>> getSubjects() async {
    try {
      final response = await _dio.get<Object?>('/academics/subjects/');
      return [
        for (final item in _asList(response.data))
          ManagedSubject.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<List<SubjectClassOffering>> getOfferings() async {
    try {
      final response = await _dio.get<Object?>('/assignments/teaching/');
      return [
        for (final item in _asList(response.data))
          SubjectClassOffering.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<ManagedSubject> saveSubject(
    ManagedSubject subject, {
    required bool create,
  }) async {
    try {
      final Response<Object?> response;
      if (create) {
        response = await _dio.post<Object?>(
          '/academics/subjects/',
          data: subject.toJson(),
        );
      } else {
        response = await _dio.patch<Object?>(
          '/academics/subjects/${subject.id}/',
          data: subject.toJson(),
        );
      }
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return ManagedSubject.fromJson(data);
      }
      return subject;
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> ensureClassOffering({
    required int classSectionId,
    required int subjectId,
  }) async {
    try {
      final existing = await getOfferings();
      final match = existing.where(
        (item) =>
            item.classSectionId == classSectionId &&
            item.subjectId == subjectId,
      );
      if (match.any((item) => item.isActive)) {
        return;
      }
      await _dio.post<void>(
        '/assignments/teaching/',
        data: {
          'class_section': classSectionId,
          'subject': subjectId,
          'is_active': true,
        },
      );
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
