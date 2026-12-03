import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final teacherRepositoryProvider = Provider<TeacherRepository>((ref) {
  return TeacherRepository(ref.watch(apiClientProvider));
});

final managedTeachersProvider =
    FutureProvider.autoDispose<List<ManagedTeacher>>((ref) {
      return ref.watch(teacherRepositoryProvider).getTeachers();
    });

class ManagedTeacher {
  const ManagedTeacher({
    required this.id,
    required this.email,
    required this.fullName,
    required this.departmentId,
    required this.employeeId,
    required this.phone,
    required this.isActive,
  });

  final int id;
  final String email;
  final String fullName;
  final int departmentId;
  final String employeeId;
  final String phone;
  final bool isActive;

  factory ManagedTeacher.fromJson(Map<String, dynamic> json) => ManagedTeacher(
    id: _asInt(json['id']),
    email: json['email'] as String? ?? '',
    fullName: json['full_name'] as String? ?? '',
    departmentId: _asInt(json['department']),
    employeeId: json['employee_id'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    isActive: json['is_active'] as bool? ?? true,
  );

  Map<String, dynamic> toJson({String password = ''}) => {
    'email': email,
    'full_name': fullName,
    'department': departmentId,
    'employee_id': employeeId,
    'phone': phone,
    'is_active': isActive,
    if (password.isNotEmpty) 'password': password,
  };
}

class ManagedDepartment {
  const ManagedDepartment({required this.id, required this.name});

  final int id;
  final String name;

  factory ManagedDepartment.fromJson(Map<String, dynamic> json) =>
      ManagedDepartment(
        id: _asInt(json['id']),
        name: '${json['code'] ?? ''} ${json['name'] ?? ''}'.trim(),
      );
}

class TeacherRepository {
  TeacherRepository(this._dio);

  final Dio _dio;

  Future<List<ManagedTeacher>> getTeachers() async {
    try {
      final response = await _dio.get<Object?>('/people/teachers/');
      return [
        for (final item in _asList(response.data))
          ManagedTeacher.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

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

  Future<void> createTeacher(ManagedTeacher teacher, String password) async {
    try {
      await _dio.post<void>(
        '/people/teachers/',
        data: teacher.toJson(password: password),
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> updateTeacher(
    ManagedTeacher teacher, {
    String password = '',
  }) async {
    try {
      await _dio.patch<void>(
        '/people/teachers/${teacher.id}/',
        data: teacher.toJson(password: password),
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
