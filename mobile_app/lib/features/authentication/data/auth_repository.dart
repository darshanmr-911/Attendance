import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/exceptions/api_exception.dart';
import '../../../core/models/auth_tokens.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_token_storage.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    dio: ref.watch(apiClientProvider),
    tokenStorage: ref.watch(secureTokenStorageProvider),
  );
});

final authenticatedProfileProvider =
    FutureProvider.autoDispose<AuthenticatedProfile>((ref) async {
      return ref.watch(authRepositoryProvider).getProfile();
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

class AuthRepository {
  AuthRepository({required this.dio, required this.tokenStorage});

  final Dio dio;
  final SecureTokenStorage tokenStorage;

  Future<String> requestEmail({
    required bool reset,
    required Map<String, String> fields,
  }) async {
    try {
      final response = await dio.post<Map<String, dynamic>>(
        reset ? '/auth/forgot-password/' : '/auth/register/',
        data: fields,
        options: Options(followRedirects: false),
      );
      return response.data?['detail'] as String? ??
          'Check your email for instructions.';
    } on DioException catch (error) {
      if ([404, 503].contains(error.response?.statusCode)) {
        throw const ApiException(
          'Account emails are not available yet. Please try again later.',
        );
      }
      throw ApiException.fromDio(error);
    }
  }

  Future<bool> hasSession() => tokenStorage.hasSession();

  Future<AuthenticatedProfile> getProfile() async {
    try {
      final response = await dio.get<Map<String, dynamic>>('/auth/profile/');
      return AuthenticatedProfile.fromJson(response.data ?? {});
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<void> login({required String email, required String password}) async {
    try {
      final response = await dio.post<Map<String, dynamic>>(
        '/auth/login/',
        data: {'email': email.trim(), 'password': password},
      );
      final tokens = AuthTokens.fromJson(response.data ?? {});
      await tokenStorage.saveTokens(
        accessToken: tokens.access,
        refreshToken: tokens.refresh,
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        throw const ApiException('Invalid email or password.', statusCode: 401);
      }
      throw ApiException.fromDio(error);
    }
  }

  Future<void> logout() async {
    final refreshToken = await tokenStorage.readRefreshToken();
    try {
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await dio.post<void>('/auth/logout/', data: {'refresh': refreshToken});
      }
    } on DioException catch (error) {
      final statusCode = error.response?.statusCode;
      if (statusCode != null && statusCode != 401 && statusCode >= 500) {
        await tokenStorage.clear();
        throw ApiException.fromDio(error);
      }
    } finally {
      await tokenStorage.clear();
    }
  }
}
