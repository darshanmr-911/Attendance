import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/exceptions/api_exception.dart';
import '../../../core/network/api_client.dart';

final attendanceReportRepositoryProvider = Provider<AttendanceReportRepository>(
  (ref) => AttendanceReportRepository(ref.watch(apiClientProvider)),
);

class AttendanceReportRepository {
  AttendanceReportRepository(this._dio);

  final Dio _dio;

  Future<List<Map<String, dynamic>>> getSummary({
    required String groupBy,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/reports/attendance/summary/',
        queryParameters: {
          'group_by': groupBy,
          if (dateFrom != null) 'date_from': _isoDate(dateFrom),
          if (dateTo != null) 'date_to': _isoDate(dateTo),
        },
      );
      final results = response.data?['results'];
      if (results is! List) return const [];
      return [
        for (final row in results)
          if (row is Map<String, dynamic>) row,
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<String> getCsv({DateTime? dateFrom, DateTime? dateTo}) async {
    try {
      final response = await _dio.get<List<int>>(
        '/reports/attendance/',
        queryParameters: {
          'export': 'csv',
          if (dateFrom != null) 'date_from': _isoDate(dateFrom),
          if (dateTo != null) 'date_to': _isoDate(dateTo),
        },
        options: Options(responseType: ResponseType.bytes),
      );
      return utf8.decode(response.data ?? const []);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  static String _isoDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
