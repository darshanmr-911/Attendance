import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final studentRepositoryProvider = Provider<StudentRepository>((ref) {
  return StudentRepository(ref.watch(apiClientProvider));
});

final managedStudentsProvider =
    FutureProvider.autoDispose<List<ManagedStudent>>((ref) {
      return ref.watch(studentRepositoryProvider).getStudents();
    });

class ManagedStudent {
  const ManagedStudent({
    required this.id,
    required this.studentId,
    required this.classSectionId,
    required this.rollNumber,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.guardianName,
    required this.guardianPhone,
    required this.isActive,
    this.additionalGuardianPhone = '',
  });

  final int id;
  final String studentId;
  final int classSectionId;
  final String rollNumber;
  final String fullName;
  final String email;
  final String phone;
  final String guardianName;
  final String guardianPhone;
  final String additionalGuardianPhone;
  final bool isActive;

  factory ManagedStudent.fromJson(Map<String, dynamic> json) => ManagedStudent(
    id: _asInt(json['id']),
    studentId: json['student_id'] as String? ?? '',
    classSectionId: _asInt(json['class_section']),
    rollNumber: json['roll_number'] as String? ?? '',
    fullName: json['full_name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    guardianName: json['guardian_name'] as String? ?? '',
    guardianPhone: json['guardian_phone'] as String? ?? '',
    additionalGuardianPhone: json['additional_guardian_phone'] as String? ?? '',
    isActive: json['is_active'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'student_id': studentId,
    'class_section': classSectionId,
    'roll_number': rollNumber,
    'full_name': fullName,
    'email': email,
    'phone': phone,
    'guardian_name': guardianName,
    'guardian_phone': _normalizePhone(guardianPhone),
    'additional_guardian_phone': _normalizePhone(additionalGuardianPhone),
    'is_active': isActive,
  };
}

class ManagedClass {
  const ManagedClass({required this.id, required this.label});

  final int id;
  final String label;

  factory ManagedClass.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? department,
    Map<String, dynamic>? year,
    Map<String, dynamic>? semester,
  }) => ManagedClass(
    id: _asInt(json['id']),
    label: [
      department?['code'] ?? 'Department ${json['department'] ?? ''}',
      year?['name'] ?? 'Year ${json['academic_year'] ?? ''}',
      semester?['name'] ?? 'Semester ${json['semester'] ?? ''}',
      '${json['name'] ?? 'Class'} ${json['section'] ?? ''}'.trim(),
    ].join(' · '),
  );
}

class StudentRepository {
  StudentRepository(this._dio);

  final Dio _dio;

  Future<List<ManagedStudent>> getStudents() async {
    try {
      final response = await _dio.get<Object?>('/people/students/');
      return [
        for (final item in _asList(response.data))
          ManagedStudent.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<List<ManagedClass>> getClasses() async {
    try {
      final responses = await Future.wait([
        _dio.get<Object?>('/academics/classes/'),
        _dio.get<Object?>('/academics/departments/'),
        _dio.get<Object?>('/academics/academic-years/'),
        _dio.get<Object?>('/academics/semesters/'),
      ]);
      final departments = _indexById(_asList(responses[1].data));
      final years = _indexById(_asList(responses[2].data));
      final semesters = _indexById(_asList(responses[3].data));
      return [
        for (final item in _asList(responses[0].data))
          ManagedClass.fromJson(
            item,
            department: departments[_asInt(item['department'])],
            year: years[_asInt(item['academic_year'])],
            semester: semesters[_asInt(item['semester'])],
          ),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> createStudent(ManagedStudent student) async {
    try {
      await _dio.post<void>('/people/students/', data: student.toJson());
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> updateStudent(ManagedStudent student) async {
    try {
      await _dio.patch<void>(
        '/people/students/${student.id}/',
        data: student.toJson(),
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> deleteStudent(int id) async {
    try {
      await _dio.delete<void>('/people/students/$id/');
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

Map<int, Map<String, dynamic>> _indexById(List<Map<String, dynamic>> items) => {
  for (final item in items) _asInt(item['id']): item,
};

List<Map<String, dynamic>> _asList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map<String, dynamic>) item,
  ];
}

String _normalizePhone(String value) =>
    value.trim().replaceAll(RegExp(r'[\s().-]'), '');
