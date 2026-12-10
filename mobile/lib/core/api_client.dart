import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'secure_storage.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? data;

  const ApiException(this.message, {this.statusCode, this.data});

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiClient {
  ApiClient({http.Client? httpClient, SecureStorage? storage, String? baseUrl})
      : _http = httpClient ?? http.Client(),
        _storage = storage ?? SecureStorage(),
        _baseUrlOverride = baseUrl;

  static String _sharedBaseUrl = AppConfig.apiBaseUrl;
  static bool _loadedSavedBaseUrl = false;

  final http.Client _http;
  final SecureStorage _storage;
  final String? _baseUrlOverride;

  String get baseUrl => _baseUrlOverride ?? _sharedBaseUrl;

  static String get sharedBaseUrl => _sharedBaseUrl;

  static void setSharedBaseUrl(String value) {
    _sharedBaseUrl = AppConfig.normalizeApiBaseUrl(value);
  }

  static void resetSharedBaseUrl(String value) {
    _sharedBaseUrl = AppConfig.normalizeApiBaseUrl(value);
  }

  Future<void> loadSavedBaseUrl() async {
    if (_loadedSavedBaseUrl) return;
    final saved = await _storage.readApiBaseUrl();
    if (saved != null && saved.trim().isNotEmpty) {
      try {
        _sharedBaseUrl = AppConfig.normalizeApiBaseUrl(saved);
      } catch (_) {
        // Keep default if saved value is invalid.
      }
    }
    _loadedSavedBaseUrl = true;
  }

  Future<void> persistBaseUrl(String value) async {
    final normalized = AppConfig.normalizeApiBaseUrl(value);
    _sharedBaseUrl = normalized;
    _loadedSavedBaseUrl = true;
    await _storage.saveApiBaseUrl(normalized);
  }

  static Future<void> persistSharedBaseUrl(SecureStorage storage, String value) async {
    final normalized = AppConfig.normalizeApiBaseUrl(value);
    _sharedBaseUrl = normalized;
    _loadedSavedBaseUrl = true;
    await storage.saveApiBaseUrl(normalized);
  }

  static Future<void> clearSavedBaseUrl(SecureStorage storage) async {
    _sharedBaseUrl = AppConfig.apiBaseUrl;
    _loadedSavedBaseUrl = true;
    await storage.clearApiBaseUrl();
  }

  Uri _uri(String path) {
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$base$cleanPath');
  }

  Future<Map<String, String>> _headers({bool auth = false}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth) {
      final token = await _storage.readToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<Map<String, dynamic>> get(String path, {bool auth = true}) async {
    return _send('GET', path, auth: auth);
  }

  Future<Map<String, dynamic>> post(String path,
      {Object? body, bool auth = false}) async {
    return _send('POST', path, body: body, auth: auth);
  }

  Future<Map<String, dynamic>> put(String path,
      {Object? body, bool auth = true}) async {
    return _send('PUT', path, body: body, auth: auth);
  }

  Future<Map<String, dynamic>> delete(String path, {bool auth = true}) async {
    return _send('DELETE', path, auth: auth);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Object? body,
    bool auth = false,
  }) async {
    try {
      await loadSavedBaseUrl();
      final uri = _uri(path);
      final headers = await _headers(auth: auth);
      final encodedBody = body == null ? null : jsonEncode(body);

      late http.Response response;
      switch (method) {
        case 'GET':
          response = await _http
              .get(uri, headers: headers)
              .timeout(AppConfig.requestTimeout);
          break;
        case 'POST':
          response = await _http
              .post(uri, headers: headers, body: encodedBody)
              .timeout(AppConfig.requestTimeout);
          break;
        case 'PUT':
          response = await _http
              .put(uri, headers: headers, body: encodedBody)
              .timeout(AppConfig.requestTimeout);
          break;
        case 'DELETE':
          response = await _http
              .delete(uri, headers: headers)
              .timeout(AppConfig.requestTimeout);
          break;
        default:
          throw ApiException('Unsupported method: $method');
      }

      return _handleResponse(response);
    } on SocketException {
      throw const ApiException(
        'Cannot reach the server. Check Server URL and connection.',
      );
    } on TimeoutException {
      throw const ApiException('Request timed out. Please try again.');
    } on http.ClientException {
      throw const ApiException('Network error. Please try again.');
    } on FormatException catch (e) {
      throw ApiException(e.message);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('Unexpected error. Please try again.');
    }
  }

  Map<String, dynamic> _handleResponse(http.Response response) {
    Map<String, dynamic> decoded = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final json = jsonDecode(response.body);
        if (json is Map<String, dynamic>) {
          decoded = json;
        }
      } catch (_) {
        // Keep decoded empty; fall back to generic message below.
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final message = _extractMessage(decoded, response.statusCode);
    final data = decoded['data'] is Map<String, dynamic>
        ? decoded['data'] as Map<String, dynamic>
        : null;
    throw ApiException(message, statusCode: response.statusCode, data: data);
  }

  String _extractMessage(Map<String, dynamic> body, int statusCode) {
    final msg = body['message'];
    if (msg is String && msg.trim().isNotEmpty) return msg;

    // Support nested/validation detail maps: {"data": {"email": "..."}}
    final data = body['data'];
    if (data is Map<String, dynamic> && data.isNotEmpty) {
      final first = data.values.first;
      if (first is String && first.trim().isNotEmpty) return first;
    }

    if (statusCode == 401) return 'Authentication required. Please sign in again.';
    if (statusCode == 404) return 'Requested resource was not found.';
    if (statusCode >= 500) return 'Server error. Please try again.';
    return 'Request failed. Please try again.';
  }
}
