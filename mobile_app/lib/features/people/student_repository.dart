import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final studentRepositoryProvider = Provider<StudentRepository>((ref) {
  return StudentRepository(ref.watch(apiClientProvider));
});

final managedStudentsProvider = FutureProvider.autoDispose
    .family<List<ManagedStudent>, String>((ref, search) {
      return ref.watch(studentRepositoryProvider).getStudents(search: search);
    });

class StudentGuardianContact {
  const StudentGuardianContact({
    this.id,
    required this.name,
    required this.phone,
    this.relationship = '',
    this.isPrimary = false,
  });

  final int? id;
  final String name;
  final String phone;
  final String relationship;
  final bool isPrimary;

  factory StudentGuardianContact.fromJson(Map<String, dynamic> json) =>
      StudentGuardianContact(
        id: json['id'] == null ? null : _asInt(json['id']),
        name: (json['name'] as String? ?? '').trim(),
        phone: (json['phone'] as String? ?? '').trim(),
        relationship: (json['relationship'] as String? ?? '').trim(),
        isPrimary: json['is_primary'] as bool? ?? false,
      );

  Map<String, dynamic> toJson({required bool isPrimaryOverride}) => {
    'name': name.trim(),
    'relationship': relationship.trim(),
    'phone': _normalizePhone(phone),
    'is_primary': isPrimaryOverride,
  };
}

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
    this.guardians = const [],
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
  final List<StudentGuardianContact> guardians;
  final bool isActive;

  List<StudentGuardianContact> get effectiveGuardians {
    if (guardians.isNotEmpty) return guardians;
    final fallback = <StudentGuardianContact>[];
    if (guardianPhone.trim().isNotEmpty || guardianName.trim().isNotEmpty) {
      fallback.add(
        StudentGuardianContact(
          name: guardianName.trim(),
          phone: guardianPhone.trim(),
          isPrimary: true,
        ),
      );
    }
    if (additionalGuardianPhone.trim().isNotEmpty &&
        additionalGuardianPhone.trim() != guardianPhone.trim()) {
      fallback.add(
        StudentGuardianContact(
          name: guardianName.trim().isEmpty
              ? 'Additional Guardian'
              : '${guardianName.trim()} (Additional)',
          phone: additionalGuardianPhone.trim(),
        ),
      );
    }
    return fallback;
  }

  factory ManagedStudent.fromJson(Map<String, dynamic> json) {
    final guardianName = json['guardian_name'] as String? ?? '';
    final guardianPhone = json['guardian_phone'] as String? ?? '';
    final additionalPhone =
        json['additional_guardian_phone'] as String? ?? '';
    final parsedGuardians = [
      for (final item in _asList(json['guardians']))
        StudentGuardianContact.fromJson(item),
    ];

    return ManagedStudent(
      id: _asInt(json['id']),
      studentId: json['student_id'] as String? ?? '',
      classSectionId: _asInt(json['class_section']),
      rollNumber: json['roll_number'] as String? ?? '',
      fullName: json['full_name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      guardianName: guardianName,
      guardianPhone: guardianPhone,
      additionalGuardianPhone: additionalPhone,
      guardians: parsedGuardians,
      isActive: json['is_active'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    final resolved = effectiveGuardians;
    final primaryName = resolved.isNotEmpty
        ? resolved.first.name.trim()
        : guardianName.trim();
    final primaryPhone = resolved.isNotEmpty
        ? _normalizePhone(resolved.first.phone)
        : _normalizePhone(guardianPhone);
    final secondaryPhone = resolved.length > 1
        ? _normalizePhone(resolved[1].phone)
        : _normalizePhone(additionalGuardianPhone);

    return {
      'student_id': studentId.trim(),
      'class_section': classSectionId,
      'roll_number': rollNumber.trim(),
      'full_name': fullName.trim(),
      'email': email.trim(),
      'phone': _normalizePhone(phone),
      'guardian_name': primaryName,
      'guardian_phone': primaryPhone,
      'additional_guardian_phone': secondaryPhone,
      if (resolved.isNotEmpty)
        'guardians': [
          for (var index = 0; index < resolved.length; index++)
            resolved[index].toJson(isPrimaryOverride: index == 0),
        ],
      'is_active': isActive,
    };
  }
}

class ManagedClass {
  const ManagedClass({
    required this.id,
    required this.label,
    this.isActive = true,
  });

  final int id;
  final String label;
  final bool isActive;

  factory ManagedClass.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? department,
    Map<String, dynamic>? year,
    Map<String, dynamic>? semester,
  }) => ManagedClass(
    id: _asInt(json['id']),
    isActive: json['is_active'] as bool? ?? true,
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

  Future<List<ManagedStudent>> getStudents({String? search}) async {
    try {
      final query = search?.trim() ?? '';
      final response = await _dio.get<Object?>(
        '/people/students/',
        queryParameters: query.isEmpty ? null : {'search': query},
      );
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
