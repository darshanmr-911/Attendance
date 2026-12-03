import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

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

  Future<ReportExportFile> getFileExport({
    required String format,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    const mimeTypes = {
      'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'pdf': 'application/pdf',
    };
    final mimeType = mimeTypes[format];
    if (mimeType == null) {
      throw ArgumentError.value(format, 'format', 'Choose xlsx or pdf.');
    }
    try {
      final response = await _dio.get<List<int>>(
        '/reports/attendance/',
        queryParameters: {
          'export': format,
          if (dateFrom != null) 'date_from': _isoDate(dateFrom),
          if (dateTo != null) 'date_to': _isoDate(dateTo),
        },
        options: Options(responseType: ResponseType.bytes),
      );
      return ReportExportFile(
        bytes: Uint8List.fromList(response.data ?? const []),
        fileName: 'attendalert-attendance.$format',
        mimeType: mimeType,
      );
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  static String _isoDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

class ReportExportFile {
  const ReportExportFile({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

final reportFileSharerProvider = Provider<ReportFileSharer>(
  (ref) => SharePlusReportFileSharer(),
);

abstract interface class ReportFileSharer {
  Future<void> share(ReportExportFile file);
}

class SharePlusReportFileSharer implements ReportFileSharer {
  @override
  Future<void> share(ReportExportFile file) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(file.bytes, mimeType: file.mimeType)],
        fileNameOverrides: [file.fileName],
        title: 'AttendAlert attendance report',
      ),
    );
  }
}
