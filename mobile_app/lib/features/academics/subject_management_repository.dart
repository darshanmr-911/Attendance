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

  Future<void> saveSubject(
    ManagedSubject subject, {
    required bool create,
  }) async {
    try {
      if (create) {
        await _dio.post<void>('/academics/subjects/', data: subject.toJson());
      } else {
        await _dio.patch<void>(
          '/academics/subjects/${subject.id}/',
          data: subject.toJson(),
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
