import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final classManagementRepositoryProvider = Provider<ClassManagementRepository>((
  ref,
) {
  return ClassManagementRepository(ref.watch(apiClientProvider));
});

final managedClassSectionsProvider =
    FutureProvider.autoDispose<List<ManagedClassSection>>((ref) {
      return ref.watch(classManagementRepositoryProvider).getClassSections();
    });

class ManagedClassSection {
  const ManagedClassSection({
    required this.id,
    required this.departmentId,
    required this.academicYearId,
    required this.semesterId,
    required this.name,
    required this.section,
    required this.capacity,
    required this.isActive,
  });

  final int id;
  final int departmentId;
  final int academicYearId;
  final int semesterId;
  final String name;
  final String section;
  final int? capacity;
  final bool isActive;

  factory ManagedClassSection.fromJson(Map<String, dynamic> json) =>
      ManagedClassSection(
        id: _asInt(json['id']),
        departmentId: _asInt(json['department']),
        academicYearId: _asInt(json['academic_year']),
        semesterId: _asInt(json['semester']),
        name: json['name'] as String? ?? '',
        section: json['section'] as String? ?? '',
        capacity: json['capacity'] is int ? json['capacity'] as int : null,
        isActive: json['is_active'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
    'department': departmentId,
    'academic_year': academicYearId,
    'semester': semesterId,
    'name': name,
    'section': section,
    'capacity': capacity,
    'is_active': isActive,
  };
}

class ClassSetupOptions {
  const ClassSetupOptions({
    required this.departments,
    required this.years,
    required this.semesters,
  });

  final List<DepartmentOption> departments;
  final List<YearOption> years;
  final List<SemesterOption> semesters;
}

class DepartmentOption {
  const DepartmentOption({required this.id, required this.label});
  final int id;
  final String label;

  factory DepartmentOption.fromJson(Map<String, dynamic> json) =>
      DepartmentOption(
        id: _asInt(json['id']),
        label: '${json['code'] ?? ''} ${json['name'] ?? ''}'.trim(),
      );
}

class YearOption {
  const YearOption({required this.id, required this.name});
  final int id;
  final String name;

  factory YearOption.fromJson(Map<String, dynamic> json) =>
      YearOption(id: _asInt(json['id']), name: json['name'] as String? ?? '');
}

class SemesterOption {
  const SemesterOption({
    required this.id,
    required this.academicYearId,
    required this.name,
  });
  final int id;
  final int academicYearId;
  final String name;

  factory SemesterOption.fromJson(Map<String, dynamic> json) => SemesterOption(
    id: _asInt(json['id']),
    academicYearId: _asInt(json['academic_year']),
    name: json['name'] as String? ?? '',
  );
}

class ClassManagementRepository {
  ClassManagementRepository(this._dio);

  final Dio _dio;

  Future<List<ManagedClassSection>> getClassSections() async {
    try {
      final response = await _dio.get<Object?>('/academics/classes/');
      return [
        for (final item in _asList(response.data))
          ManagedClassSection.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<ClassSetupOptions> getSetupOptions() async {
    try {
      final responses = await Future.wait([
        _dio.get<Object?>('/academics/departments/'),
        _dio.get<Object?>('/academics/academic-years/'),
        _dio.get<Object?>('/academics/semesters/'),
      ]);
      return ClassSetupOptions(
        departments: [
          for (final item in _asList(responses[0].data))
            DepartmentOption.fromJson(item),
        ],
        years: [
          for (final item in _asList(responses[1].data))
            YearOption.fromJson(item),
        ],
        semesters: [
          for (final item in _asList(responses[2].data))
            SemesterOption.fromJson(item),
        ],
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> createClassSection(ManagedClassSection classSection) async {
    try {
      await _dio.post<void>('/academics/classes/', data: classSection.toJson());
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> updateClassSection(ManagedClassSection classSection) async {
    try {
      await _dio.patch<void>(
        '/academics/classes/${classSection.id}/',
        data: classSection.toJson(),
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
