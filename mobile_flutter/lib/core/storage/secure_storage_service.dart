import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorageService {
  final FlutterSecureStorage _storage;

  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const _kAccessToken = 'ers_access_token';
  static const _kRefreshToken = 'ers_refresh_token';
  static const _kUserRole = 'ers_user_role';
  static const _kUserId = 'ers_user_id';

  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String role,
    required String userId,
  }) async {
    await _storage.write(key: _kAccessToken, value: accessToken);
    await _storage.write(key: _kRefreshToken, value: refreshToken);
    await _storage.write(key: _kUserRole, value: role);
    await _storage.write(key: _kUserId, value: userId);
  }

  Future<String?> getAccessToken() => _storage.read(key: _kAccessToken);
  Future<String?> getRefreshToken() => _storage.read(key: _kRefreshToken);
  Future<String?> getRole() => _storage.read(key: _kUserRole);
  Future<String?> getUserId() => _storage.read(key: _kUserId);

  Future<void> clearSession() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kRefreshToken);
    await _storage.delete(key: _kUserRole);
    await _storage.delete(key: _kUserId);
  }
}
