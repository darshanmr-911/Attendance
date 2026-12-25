import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/exceptions/api_exception.dart';
import '../../../core/network/api_client.dart';

final smsNotificationRepositoryProvider = Provider<SmsNotificationRepository>(
  (ref) => SmsNotificationRepository(ref.watch(apiClientProvider)),
);

final smsNotificationsProvider =
    FutureProvider.autoDispose<List<SmsNotification>>((ref) {
      return ref.watch(smsNotificationRepositoryProvider).getNotifications();
    });

class SmsBulkRetryResult {
  const SmsBulkRetryResult({
    required this.attempted,
    required this.sent,
    required this.failed,
  });

  final int attempted;
  final int sent;
  final int failed;

  factory SmsBulkRetryResult.fromJson(Map<String, dynamic> json) {
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return SmsBulkRetryResult(
      attempted: asInt(json['attempted']),
      sent: asInt(json['sent']),
      failed: asInt(json['failed']),
    );
  }
}

class SmsNotification {
  const SmsNotification({
    required this.id,
    required this.type,
    required this.status,
    required this.studentId,
    required this.studentName,
    required this.recipient,
    required this.attemptCount,
    required this.providerMessageId,
    required this.lastError,
    required this.createdAt,
    this.providerStatus = '',
    this.subjectName = '',
    this.attendanceDate = '',
    this.period,
    this.attendanceStatus = '',
    this.body = '',
    this.nextRetryAt,
    this.sentAt,
    this.deliveredAt,
  });

  final int id;
  final String type;
  final String status;
  final String providerStatus;
  final String studentId;
  final String studentName;
  final String subjectName;
  final String attendanceDate;
  final int? period;
  final String attendanceStatus;
  final String recipient;
  final String body;
  final int attemptCount;
  final String providerMessageId;
  final String lastError;
  final DateTime? nextRetryAt;
  final DateTime? sentAt;
  final DateTime? deliveredAt;
  final DateTime? createdAt;

  bool get canRetry =>
      providerStatus != 'submitting' &&
      providerStatus != 'unknown' &&
      (status == 'failed' || status == 'pending');

  bool get canRefreshStatus =>
      status == 'sent' && providerMessageId.isNotEmpty;

  factory SmsNotification.fromJson(Map<String, dynamic> json) {
    int asInt(Object? value) =>
        value is int ? value : int.tryParse('$value') ?? 0;
    return SmsNotification(
      id: asInt(json['id']),
      type: json['notification_type'] as String? ?? '',
      status: json['status'] as String? ?? '',
      providerStatus: json['provider_status'] as String? ?? '',
      studentId: json['student_id'] as String? ?? '',
      studentName: json['student_name'] as String? ?? 'Student',
      subjectName: json['subject_name'] as String? ?? '',
      attendanceDate: json['attendance_date'] as String? ?? '',
      period: json['period'] == null ? null : asInt(json['period']),
      attendanceStatus: json['attendance_status'] as String? ?? '',
      recipient: json['recipient'] as String? ?? '',
      body: json['body'] as String? ?? '',
      attemptCount: asInt(json['attempt_count']),
      providerMessageId: json['provider_message_id'] as String? ?? '',
      lastError: json['last_error'] as String? ?? '',
      nextRetryAt: DateTime.tryParse(json['next_retry_at'] as String? ?? ''),
      sentAt: DateTime.tryParse(json['sent_at'] as String? ?? ''),
      deliveredAt: DateTime.tryParse(json['delivered_at'] as String? ?? ''),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    );
  }
}

class SmsNotificationRepository {
  SmsNotificationRepository(this._dio);

  final Dio _dio;

  Future<List<SmsNotification>> getNotifications({
    String? status,
    int? assignmentId,
    String? attendanceDate,
    int? period,
  }) async {
    try {
      final params = <String, Object>{
        if (status != null && status.isNotEmpty) 'status': status,
        'assignment': ?assignmentId,
        if (attendanceDate != null && attendanceDate.isNotEmpty)
          'attendance_date': attendanceDate,
        'period': ?period,
      };
      final response = await _dio.get<Object?>(
        '/notifications/sms/',
        queryParameters: params.isEmpty ? null : params,
      );
      final data = response.data;
      final rows = data is List
          ? data
          : data is Map<String, dynamic>
          ? data['results'] as List? ?? const []
          : const [];
      return [
        for (final row in rows)
          if (row is Map<String, dynamic>) SmsNotification.fromJson(row),
      ];
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<SmsNotification> retryNotification(int id) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/notifications/sms/$id/retry/',
      );
      return SmsNotification.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<SmsBulkRetryResult> retryAllFailed() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/notifications/sms/retry-failed/',
      );
      return SmsBulkRetryResult.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<SmsNotification> refreshDeliveryStatus(int id) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/notifications/sms/$id/refresh-status/',
      );
      return SmsNotification.fromJson(response.data ?? const {});
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}
