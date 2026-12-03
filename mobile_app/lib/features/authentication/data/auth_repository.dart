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

class AuthRepository {
  AuthRepository({required this.dio, required this.tokenStorage});

  final Dio dio;
  final SecureTokenStorage tokenStorage;

  Future<bool> hasSession() => tokenStorage.hasSession();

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
      throw ApiException.fromDio(error);
    }
  }

  Future<void> logout() async {
    final refreshToken = await tokenStorage.readRefreshToken();
    try {
      if (refreshToken != null) {
        await dio.post<void>('/auth/logout/', data: {'refresh': refreshToken});
      }
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
    await tokenStorage.clear();
  }
}
