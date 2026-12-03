import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final departmentRepositoryProvider = Provider<DepartmentRepository>((ref) {
  return DepartmentRepository(ref.watch(apiClientProvider));
});

final departmentsProvider = FutureProvider.autoDispose<List<ManagedDepartment>>(
  (ref) {
    return ref.watch(departmentRepositoryProvider).getDepartments();
  },
);

class ManagedDepartment {
  const ManagedDepartment({
    required this.id,
    required this.name,
    required this.code,
    required this.description,
    required this.isActive,
  });

  final int id;
  final String name;
  final String code;
  final String description;
  final bool isActive;

  factory ManagedDepartment.fromJson(Map<String, dynamic> json) =>
      ManagedDepartment(
        id: _asInt(json['id']),
        name: json['name'] as String? ?? '',
        code: json['code'] as String? ?? '',
        description: json['description'] as String? ?? '',
        isActive: json['is_active'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
    'name': name,
    'code': code,
    'description': description,
    'is_active': isActive,
  };
}

class DepartmentRepository {
  DepartmentRepository(this._dio);

  final Dio _dio;

  Future<List<ManagedDepartment>> getDepartments() async {
    try {
      final response = await _dio.get<Object?>('/academics/departments/');
      return [
        for (final item in _asList(response.data))
          ManagedDepartment.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> createDepartment(ManagedDepartment department) async {
    try {
      await _dio.post<void>(
        '/academics/departments/',
        data: department.toJson(),
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> updateDepartment(ManagedDepartment department) async {
    try {
      await _dio.patch<void>(
        '/academics/departments/${department.id}/',
        data: department.toJson(),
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
