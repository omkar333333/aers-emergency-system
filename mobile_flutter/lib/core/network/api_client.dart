import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../storage/secure_storage_service.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final bool isNetworkError;
  final bool isRateLimited;
  final bool isSessionExpired;

  ApiException({
    required this.statusCode,
    required this.message,
    this.isNetworkError = false,
    this.isRateLimited = false,
    this.isSessionExpired = false,
  });

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiClient {
  final SecureStorageService _storage;
  final http.Client _http;

  ApiClient({SecureStorageService? storage, http.Client? client})
      : _storage = storage ?? SecureStorageService(),
        _http = client ?? http.Client();

  Uri _uri(String path) => Uri.parse('${AppConfig.apiBaseUrl}$path');

  Future<Map<String, String>> _headers({bool auth = true}) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (auth) {
      final token = await _storage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<bool> _tryRefresh() async {
    final refreshToken = await _storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final res = await _http
          .post(
            _uri('/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        await _storage.saveSession(
          accessToken: data['access_token'] as String,
          refreshToken: data['refresh_token'] as String,
          role: data['role'] as String,
          userId: data['user_id'] as String,
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    bool retryOn401 = true,
  }) async {
    try {
      final headers = await _headers(auth: auth);
      final uri = _uri(path);
      final encoded = body != null ? jsonEncode(body) : null;

      final timeout = path.startsWith('/auth/')
          ? const Duration(seconds: 35)
          : const Duration(seconds: 18);

      http.Response res;
      switch (method.toUpperCase()) {
        case 'GET':
          res = await _http.get(uri, headers: headers).timeout(timeout);
          break;
        case 'POST':
          res = await _http.post(uri, headers: headers, body: encoded).timeout(timeout);
          break;
        case 'PATCH':
          res = await _http.patch(uri, headers: headers, body: encoded).timeout(timeout);
          break;
        case 'DELETE':
          res = await _http.delete(uri, headers: headers).timeout(timeout);
          break;
        default:
          throw UnsupportedError('HTTP method $method not supported');
      }

      if (res.statusCode == 401 && auth && retryOn401) {
        final refreshed = await _tryRefresh();
        if (refreshed) {
          return await request(method, path, body: body, auth: auth, retryOn401: false);
        }
        throw ApiException(
          statusCode: 401,
          message: 'Session expired. Please log in again.',
          isSessionExpired: true,
        );
      }

      if (res.statusCode == 429) {
        throw ApiException(
          statusCode: 429,
          message: 'Too many requests. Rate limit reached; retrying safely.',
          isRateLimited: true,
        );
      }

      if (res.statusCode >= 500) {
        throw ApiException(
          statusCode: res.statusCode,
          message: 'Backend server unavailable (${res.statusCode}). SOS remains safely queued.',
          isNetworkError: true,
        );
      }

      if (res.statusCode >= 400) {
        String detail = 'Request failed (${res.statusCode})';
        try {
          final errJson = jsonDecode(res.body) as Map<String, dynamic>;
          final rawDetail = errJson['detail'];
          if (rawDetail is List && rawDetail.isNotEmpty) {
            detail = rawDetail
                .map((e) => (e is Map && e['msg'] != null) ? e['msg'].toString() : e.toString())
                .join(' • ');
          } else if (rawDetail != null) {
            detail = rawDetail.toString();
          }
        } catch (_) {}
        throw ApiException(statusCode: res.statusCode, message: detail);
      }

      if (res.body.isEmpty) return null;
      return jsonDecode(res.body);
    } on SocketException {
      throw ApiException(
        statusCode: 0,
        message: 'Internet unavailable. Offline mode active.',
        isNetworkError: true,
      );
    } on TimeoutException {
      throw ApiException(
        statusCode: 0,
        message: 'Connection timed out. Backend may be unreachable.',
        isNetworkError: true,
      );
    }
  }

  Future<dynamic> uploadMultipart(
    String path,
    String filePath, {
    String fieldName = 'file',
    bool retryOn401 = true,
  }) async {
    try {
      final token = await _storage.getAccessToken();
      final req = http.MultipartRequest('POST', _uri(path));
      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
      req.files.add(await http.MultipartFile.fromPath(fieldName, filePath));
      final streamed = await req.send().timeout(const Duration(seconds: 25));
      final res = await http.Response.fromStream(streamed);

      if (res.statusCode == 401 && retryOn401) {
        final refreshed = await _tryRefresh();
        if (refreshed) {
          return await uploadMultipart(path, filePath, fieldName: fieldName, retryOn401: false);
        }
        throw ApiException(
          statusCode: 401,
          message: 'Session expired. Please sign in again.',
          isSessionExpired: true,
        );
      }

      if (res.statusCode >= 400) {
        String detail = 'Upload failed (${res.statusCode})';
        try {
          final errJson = jsonDecode(res.body) as Map<String, dynamic>;
          detail = (errJson['detail'] ?? detail).toString();
        } catch (_) {}
        throw ApiException(statusCode: res.statusCode, message: detail);
      }
      return jsonDecode(res.body);
    } on SocketException {
      throw ApiException(
        statusCode: 0,
        message: 'Internet unavailable. Upload failed; previous image preserved.',
        isNetworkError: true,
      );
    } on TimeoutException {
      throw ApiException(
        statusCode: 0,
        message: 'Upload timed out. Previous image preserved.',
        isNetworkError: true,
      );
    }
  }
}
