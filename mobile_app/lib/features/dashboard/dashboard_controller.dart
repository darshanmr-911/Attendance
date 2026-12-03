import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/api_exception.dart';
import '../../core/network/api_client.dart';

final backendHealthProvider = FutureProvider.autoDispose<BackendHealth>((
  ref,
) async {
  try {
    final response = await ref
        .watch(apiClientProvider)
        .get<Map<String, dynamic>>('/health/');
    return BackendHealth.fromJson(response.data ?? {});
  } on DioException catch (error) {
    throw ApiException.fromDio(error);
  }
});

final dashboardSummaryProvider = FutureProvider.autoDispose<DashboardSummary>((ref) async {
  try {
    final response = await ref
        .watch(apiClientProvider)
        .get<Map<String, dynamic>>('/dashboard/summary/');
    return DashboardSummary.fromJson(response.data ?? {});
  } on DioException catch (error) {
    throw ApiException.fromDio(error);
  }
});

class BackendHealth {
  const BackendHealth({required this.status, required this.application});

  final String status;
  final String application;

  factory BackendHealth.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final application = json['application'];
    if (status is! String || application is! String) {
      throw const ApiException('The server returned an invalid health status.');
    }
    return BackendHealth(status: status, application: application);
  }
}

class DashboardSummary {
  const DashboardSummary({
    required this.isHod,
    required this.students,
    required this.teachers,
    required this.classes,
    required this.subjects,
    required this.shortageCount,
    required this.attendancePercentage,
    required this.present,
    required this.late,
    required this.absent,
    required this.monthlyActivity,
  });

  final int students;
  final bool isHod;
  final int teachers;
  final int classes;
  final int subjects;
  final int shortageCount;
  final String? attendancePercentage;
  final int present;
  final int late;
  final int absent;
  final List<DashboardMonthSummary> monthlyActivity;

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    final counts = json['counts'];
    final today = json['today'];
    if (counts is! Map<String, dynamic> || today is! Map<String, dynamic>) {
      throw const ApiException('The server returned an invalid dashboard summary.');
    }
    int value(Map<String, dynamic> data, String key) => data[key] is int ? data[key] as int : 0;
    return DashboardSummary(
      isHod: json['role'] == 'hod',
      students: value(counts, 'students'),
      teachers: value(counts, 'teachers'),
      classes: value(counts, 'classes'),
      subjects: value(counts, 'subjects'),
      shortageCount: value(json, 'shortage_count'),
      attendancePercentage: today['attendance_percentage'] as String?,
      present: value(today, 'present'),
      late: value(today, 'late'),
      absent: value(today, 'absent'),
      monthlyActivity: (json['monthly_activity'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DashboardMonthSummary.fromJson)
          .toList(growable: false),
    );
  }
}

class DashboardMonthSummary {
  const DashboardMonthSummary({
    required this.month,
    required this.present,
    required this.late,
    required this.absent,
    required this.excused,
    required this.attendancePercentage,
  });

  final DateTime month;
  final int present;
  final int late;
  final int absent;
  final int excused;
  final String? attendancePercentage;

  factory DashboardMonthSummary.fromJson(Map<String, dynamic> json) {
    final value = json['month'];
    final month = value is String ? DateTime.tryParse('$value-01') : null;
    if (month == null) {
      throw const ApiException('The server returned an invalid monthly summary.');
    }
    int count(String key) => json[key] is int ? json[key] as int : 0;
    return DashboardMonthSummary(
      month: month,
      present: count('present'),
      late: count('late'),
      absent: count('absent'),
      excused: count('excused'),
      attendancePercentage: json['attendance_percentage'] as String?,
    );
  }
}
