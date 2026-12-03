import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final termManagementRepositoryProvider = Provider<TermManagementRepository>((
  ref,
) {
  return TermManagementRepository(ref.watch(apiClientProvider));
});

final academicYearsProvider =
    FutureProvider.autoDispose<List<ManagedAcademicYear>>((ref) {
      return ref.watch(termManagementRepositoryProvider).getAcademicYears();
    });

final semestersProvider = FutureProvider.autoDispose<List<ManagedSemester>>((
  ref,
) {
  return ref.watch(termManagementRepositoryProvider).getSemesters();
});

class ManagedAcademicYear {
  const ManagedAcademicYear({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.isCurrent,
  });

  final int id;
  final String name;
  final String startDate;
  final String endDate;
  final bool isCurrent;

  factory ManagedAcademicYear.fromJson(Map<String, dynamic> json) =>
      ManagedAcademicYear(
        id: _asInt(json['id']),
        name: json['name'] as String? ?? '',
        startDate: json['start_date'] as String? ?? '',
        endDate: json['end_date'] as String? ?? '',
        isCurrent: json['is_current'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
    'name': name,
    'start_date': startDate,
    'end_date': endDate,
    'is_current': isCurrent,
  };
}

class ManagedSemester {
  const ManagedSemester({
    required this.id,
    required this.academicYearId,
    required this.academicYearName,
    required this.number,
    required this.name,
    required this.startDate,
    required this.endDate,
  });

  final int id;
  final int academicYearId;
  final String academicYearName;
  final int number;
  final String name;
  final String startDate;
  final String endDate;

  factory ManagedSemester.fromJson(Map<String, dynamic> json) =>
      ManagedSemester(
        id: _asInt(json['id']),
        academicYearId: _asInt(json['academic_year']),
        academicYearName: json['academic_year_name'] as String? ?? '',
        number: _asInt(json['number']),
        name: json['name'] as String? ?? '',
        startDate: json['start_date'] as String? ?? '',
        endDate: json['end_date'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    'academic_year': academicYearId,
    'number': number,
    'name': name,
    'start_date': startDate,
    'end_date': endDate,
  };
}

class TermManagementRepository {
  TermManagementRepository(this._dio);

  final Dio _dio;

  Future<List<ManagedAcademicYear>> getAcademicYears() async {
    try {
      final response = await _dio.get<Object?>('/academics/academic-years/');
      return [
        for (final item in _asList(response.data))
          ManagedAcademicYear.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<List<ManagedSemester>> getSemesters() async {
    try {
      final response = await _dio.get<Object?>('/academics/semesters/');
      return [
        for (final item in _asList(response.data))
          ManagedSemester.fromJson(item),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> saveAcademicYear(
    ManagedAcademicYear year, {
    required bool create,
  }) async {
    try {
      if (create) {
        await _dio.post<void>(
          '/academics/academic-years/',
          data: year.toJson(),
        );
      } else {
        await _dio.patch<void>(
          '/academics/academic-years/${year.id}/',
          data: year.toJson(),
        );
      }
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> saveSemester(
    ManagedSemester semester, {
    required bool create,
  }) async {
    try {
      if (create) {
        await _dio.post<void>('/academics/semesters/', data: semester.toJson());
      } else {
        await _dio.patch<void>(
          '/academics/semesters/${semester.id}/',
          data: semester.toJson(),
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
