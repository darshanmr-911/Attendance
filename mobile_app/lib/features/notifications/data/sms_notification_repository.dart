import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/exceptions/api_exception.dart';
import '../../../core/network/api_client.dart';

final smsNotificationsProvider = FutureProvider.autoDispose<List<SmsNotification>>((
  ref,
) async {
  try {
    final response = await ref.watch(apiClientProvider).get<Object?>(
      '/notifications/sms/',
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
});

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
  });

  final int id;
  final String type;
  final String status;
  final String studentId;
  final String studentName;
  final String recipient;
  final int attemptCount;
  final String providerMessageId;
  final String lastError;
  final DateTime? createdAt;

  factory SmsNotification.fromJson(Map<String, dynamic> json) {
    int asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;
    return SmsNotification(
      id: asInt(json['id']),
      type: json['notification_type'] as String? ?? '',
      status: json['status'] as String? ?? '',
      studentId: json['student_id'] as String? ?? '',
      studentName: json['student_name'] as String? ?? 'Student',
      recipient: json['recipient'] as String? ?? '',
      attemptCount: asInt(json['attempt_count']),
      providerMessageId: json['provider_message_id'] as String? ?? '',
      lastError: json['last_error'] as String? ?? '',
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    );
  }
}
