import '../exceptions/api_exception.dart';

class AuthTokens {
  const AuthTokens({required this.access, required this.refresh});

  final String access;
  final String refresh;

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    final access = json['access'];
    final refresh = json['refresh'];
    if (access is! String || refresh is! String) {
      throw const ApiException(
        'The server returned an invalid login response.',
      );
    }
    return AuthTokens(access: access, refresh: refresh);
  }
}
