import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/exceptions/api_exception.dart';
import '../../../core/network/api_client.dart';

final authenticatedProfileProvider =
    FutureProvider.autoDispose<AuthenticatedProfile>((ref) async {
      try {
        final response = await ref
            .watch(apiClientProvider)
            .get<Map<String, dynamic>>('/auth/profile/');
        return AuthenticatedProfile.fromJson(response.data ?? {});
      } on DioException catch (error) {
        throw ApiException.fromDio(error);
      }
    });

class AuthenticatedProfile {
  const AuthenticatedProfile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
  });

  final String id;
  final String email;
  final String fullName;
  final String role;

  factory AuthenticatedProfile.fromJson(Map<String, dynamic> json) {
    if (json['id'] is! String ||
        json['email'] is! String ||
        json['full_name'] is! String ||
        json['role'] is! String) {
      throw const ApiException('The server returned an invalid user profile.');
    }
    return AuthenticatedProfile(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['full_name'] as String,
      role: json['role'] as String,
    );
  }
}
