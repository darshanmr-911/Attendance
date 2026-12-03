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
