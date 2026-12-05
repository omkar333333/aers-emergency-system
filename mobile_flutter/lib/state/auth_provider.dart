import 'dart:async';

import 'package:flutter/material.dart';

import '../core/network/api_client.dart';
import '../core/notifications/fcm_service.dart';
import '../core/storage/secure_storage_service.dart';
import '../models/models.dart';

class AuthProvider extends ChangeNotifier {
  final ApiClient apiClient;
  final SecureStorageService storage;

  UserProfile? currentUser;
  bool isLoading = false;
  String? errorMessage;

  AuthProvider({ApiClient? api, SecureStorageService? secureStorage})
      : storage = secureStorage ?? SecureStorageService(),
        apiClient = api ?? ApiClient(storage: secureStorage ?? SecureStorageService());

  bool get isAuthenticated => currentUser != null;

  void clearError() {
    if (errorMessage != null) {
      errorMessage = null;
      notifyListeners();
    }
  }

  Future<bool> restoreSession() async {
    final token = await storage.getAccessToken();
    if (token == null || token.isEmpty) return false;
    try {
      final data = await apiClient.request('GET', '/auth/me') as Map<String, dynamic>;
      currentUser = UserProfile.fromJson(data);
      notifyListeners();
      return true;
    } catch (_) {
      await storage.clearSession();
      return false;
    }
  }

  Future<bool> login(String email, String password) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final res = await apiClient.request(
        'POST',
        '/auth/login',
        body: {'email': email.trim(), 'password': password},
        auth: false,
      ) as Map<String, dynamic>;

      await storage.saveSession(
        accessToken: res['access_token'] as String,
        refreshToken: res['refresh_token'] as String,
        role: res['role'] as String,
        userId: res['user_id'] as String,
      );

      final me = await apiClient.request('GET', '/auth/me') as Map<String, dynamic>;
      currentUser = UserProfile.fromJson(me);
      unawaited(FcmService(apiClient).registerTokenIfAvailable());
      isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    }
    isLoading = false;
    notifyListeners();
    return false;
  }

  Future<bool> register({
    required String email,
    required String phone,
    required String fullName,
    required String password,
    required String role,
    required bool locationConsent,
    String? responderType,
    String? badgeNo,
    String? organization,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      await apiClient.request(
        'POST',
        '/auth/register',
        auth: false,
        body: {
          'email': email.trim(),
          'phone': phone.trim(),
          'full_name': fullName.trim(),
          'password': password,
          'role': role,
          'location_consent_granted': locationConsent,
          if (role == 'RESPONDER') ...{
            'responder_type': responderType ?? 'ambulance',
            'badge_or_license_no': badgeNo,
            'organization': organization,
          },
        },
      );
      isLoading = false;
      notifyListeners();
      return await login(email, password);
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    }
    isLoading = false;
    notifyListeners();
    return false;
  }

  Future<void> refreshProfile() async {
    final me = await apiClient.request('GET', '/auth/me') as Map<String, dynamic>;
    currentUser = UserProfile.fromJson(me);
    notifyListeners();
  }

  Future<void> uploadProfileImage(String filePath) async {
    final res = await apiClient.uploadMultipart('/users/me/profile-image', filePath)
        as Map<String, dynamic>;
    currentUser = UserProfile.fromJson(res);
    notifyListeners();
  }

  Future<void> deleteProfileImage() async {
    final res = await apiClient.request('DELETE', '/users/me/profile-image')
        as Map<String, dynamic>;
    currentUser = UserProfile.fromJson(res);
    notifyListeners();
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    final res = await apiClient.request(
      'POST',
      '/auth/forgot-password',
      auth: false,
      body: {'email': email.trim()},
    ) as Map<String, dynamic>;
    return res;
  }

  Future<void> resetPassword(String token, String newPassword) async {
    await apiClient.request(
      'POST',
      '/auth/reset-password',
      auth: false,
      body: {'token': token.trim(), 'new_password': newPassword},
    );
  }

  Future<void> logout() async {
    await storage.clearSession();
    currentUser = null;
    notifyListeners();
  }
}
