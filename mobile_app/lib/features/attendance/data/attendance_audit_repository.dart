import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/exceptions/api_exception.dart';
import '../../../core/network/api_client.dart';

final attendanceAuditRepositoryProvider = Provider<AttendanceAuditRepository>((
  ref,
) {
  return AttendanceAuditRepository(ref.watch(apiClientProvider));
});

class AttendanceAuditEvent {
  const AttendanceAuditEvent({
    required this.id,
    required this.attendanceRecordId,
    required this.assignmentId,
    required this.actorName,
    required this.action,
    required this.oldValues,
    required this.newValues,
    required this.createdAt,
  });

  final int id;
  final int? attendanceRecordId;
  final int assignmentId;
  final String? actorName;
  final String action;
  final Map<String, dynamic> oldValues;
  final Map<String, dynamic> newValues;
  final DateTime? createdAt;

  factory AttendanceAuditEvent.fromJson(Map<String, dynamic> json) =>
      AttendanceAuditEvent(
        id: _asInt(json['id']),
        attendanceRecordId: json['attendance_record'] == null
            ? null
            : _asInt(json['attendance_record']),
        assignmentId: _asInt(json['assignment']),
        actorName: json['actor_name'] as String?,
        action: json['action'] as String? ?? '',
        oldValues: _asMap(json['old_values']),
        newValues: _asMap(json['new_values']),
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}

class AttendanceAuditPage {
  const AttendanceAuditPage({required this.events, required this.hasMore});

  final List<AttendanceAuditEvent> events;
  final bool hasMore;
}

class AttendanceAuditRepository {
  AttendanceAuditRepository(this._dio);

  final Dio _dio;

  Future<AttendanceAuditPage> getEvents({
    int page = 1,
    String? action,
    int? period,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    try {
      final params = <String, Object>{
        'page': page,
        'page_size': 100,
        if (action != null && action.isNotEmpty) 'action': action,
        if (period != null) 'period': period,
        if (dateFrom != null) 'date_from': _isoDate(dateFrom),
        if (dateTo != null) 'date_to': _isoDate(dateTo),
      };
      final response = await _dio.get<Object?>(
        '/attendance/audit/',
        queryParameters: params,
      );
      final body = _asMap(response.data);
      return AttendanceAuditPage(
        events: [
          for (final item in _asList(body['results']))
            AttendanceAuditEvent.fromJson(item),
        ],
        hasMore: body['next'] != null,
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

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

Map<String, dynamic> _asMap(Object? value) =>
    value is Map<String, dynamic> ? value : const {};

List<Map<String, dynamic>> _asList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map<String, dynamic>) item,
  ];
}
