import 'package:dio/dio.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  factory ApiException.fromDio(DioException error) {
    final nestedError = error.error;
    if (nestedError is ApiException) return nestedError;

    final data = error.response?.data;
    final statusCode = error.response?.statusCode;
    if (statusCode != null && statusCode >= 500) {
      return ApiException(
        'AttendAlert encountered a server error. Please try again later.',
        statusCode: statusCode,
      );
    }

    if (data is Map) {
      final detail = data['detail'];
      if (detail is String && detail.isNotEmpty) {
        return ApiException(detail, statusCode: statusCode);
      }

      for (final entry in data.entries) {
        final value = entry.value;
        if (value is List && value.isNotEmpty) {
          if (entry.key == 'non_field_errors') {
            return ApiException('${value.first}', statusCode: statusCode);
          }
          return ApiException(
            '${entry.key}: ${value.first}',
            statusCode: statusCode,
          );
        }
      }
    }

    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return const ApiException(
        'Connection timed out. Check that the server is reachable and try again.',
      );
    }

    if (error.response == null) {
      return const ApiException(
        'Unable to reach AttendAlert. Check your connection and try again.',
      );
    }
    return ApiException(
      'The request failed (${statusCode ?? 'unknown'}). Try again.',
      statusCode: statusCode,
    );
  }

  @override
  String toString() => message;
}
