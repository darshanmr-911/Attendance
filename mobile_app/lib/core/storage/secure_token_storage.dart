import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/app_constants.dart';

class SecureTokenStorage {
  SecureTokenStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Map<String, String> _fallbackMemoryStore = {};

  bool get _hasPlatformChannelBinding {
    try {
      WidgetsBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _readKey(String key) async {
    if (!_hasPlatformChannelBinding) {
      return _fallbackMemoryStore[key];
    }
    try {
      return await _storage.read(key: key);
    } on MissingPluginException {
      return _fallbackMemoryStore[key];
    } on PlatformException {
      return _fallbackMemoryStore[key];
    }
  }

  Future<void> _writeKey(String key, String value) async {
    _fallbackMemoryStore[key] = value;
    if (!_hasPlatformChannelBinding) return;
    try {
      await _storage.write(key: key, value: value);
    } on MissingPluginException {
      // Headless unit/widget test fallback keeps value in memory.
    }
  }

  Future<void> _deleteKey(String key) async {
    _fallbackMemoryStore.remove(key);
    if (!_hasPlatformChannelBinding) return;
    try {
      await _storage.delete(key: key);
    } on MissingPluginException {
      // Headless unit/widget test fallback already removed key from memory.
    }
  }

  Future<String?> readAccessToken() => _readKey(AppConstants.accessTokenKey);

  Future<String?> readRefreshToken() => _readKey(AppConstants.refreshTokenKey);

  Future<bool> hasSession() async {
    final access = await readAccessToken();
    final refresh = await readRefreshToken();
    return access != null &&
        access.isNotEmpty &&
        refresh != null &&
        refresh.isNotEmpty;
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _writeKey(AppConstants.accessTokenKey, accessToken);
    await _writeKey(AppConstants.refreshTokenKey, refreshToken);
  }

  static const _deviceKey = 'attendalert_teacher_device_v1';

  Future<String?> readDevice() => _readKey(_deviceKey);

  Future<void> saveDevice(String value) =>
      _storage.write(key: _deviceKey, value: value);

  Future<void> removeDevice() => _deleteKey(_deviceKey);

  Future<void> clear() async {
    await _deleteKey(_deviceKey);
    await _deleteKey(AppConstants.accessTokenKey);
    await _deleteKey(AppConstants.refreshTokenKey);
  }
}
