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
      final extracted = _extractMapMessage(data);
      if (extracted != null && extracted.isNotEmpty) {
        return ApiException(extracted, statusCode: statusCode);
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

  static String? _extractMapMessage(Map<dynamic, dynamic> data) {
    final detail = data['detail'];
    if (detail is String && detail.isNotEmpty) {
      return detail;
    }
    final nonField = data['non_field_errors'];
    if (nonField is List && nonField.isNotEmpty) {
      return '${nonField.first}';
    }
    for (final entry in data.entries) {
      final key = '${entry.key}';
      final value = entry.value;
      if (value is List && value.isNotEmpty) {
        final first = value.first;
        if (first is Map) {
          final nested = _extractMapMessage(first);
          if (nested != null) return nested;
        }
        if (key == 'non_field_errors') {
          return '$first';
        }
        return '$key: $first';
      }
      if (value is Map) {
        final nested = _extractMapMessage(value);
        if (nested != null) return nested;
      }
      if (value is String && value.isNotEmpty) {
        return '$key: $value';
      }
    }
    return null;
  }

  @override
  String toString() => message;
}
