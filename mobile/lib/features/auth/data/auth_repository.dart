import '../../../core/api_client.dart';
import '../../../core/secure_storage.dart';

class AuthUser {
  final String id;
  final String email;
  final String? displayName;

  const AuthUser({
    required this.id,
    required this.email,
    this.displayName,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: (json['id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      displayName: json['display_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'display_name': displayName,
      };
}

class AuthSession {
  final String token;
  final AuthUser user;

  const AuthSession({required this.token, required this.user});
}

class AuthRepository {
  AuthRepository({ApiClient? apiClient, SecureStorage? storage})
      : _api = apiClient ?? ApiClient(),
        _storage = storage ?? SecureStorage();

  final ApiClient _api;
  final SecureStorage _storage;

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final response = await _api.post('/auth/login', body: {
      'email': email.trim(),
      'password': password,
    });

    return _persistSessionFromResponse(response);
  }

  Future<AuthSession> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final payload = <String, dynamic>{
      'email': email.trim(),
      'password': password,
    };
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) {
      payload['display_name'] = name;
    }

    final response = await _api.post('/auth/register', body: payload);
    return _persistSessionFromResponse(response);
  }

  Future<AuthUser> fetchCurrentUser() async {
    final response = await _api.get('/auth/me', auth: true);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    final userJson = data['user'] as Map<String, dynamic>? ?? {};
    final user = AuthUser.fromJson(userJson);
    await _storage.saveUser(user.toJson());
    return user;
  }

  Future<AuthSession?> restoreSession() async {
    final token = await _storage.readToken();
    if (token == null || token.isEmpty) return null;

    final cachedUser = await _storage.readUser();
    if (cachedUser != null) {
      return AuthSession(token: token, user: AuthUser.fromJson(cachedUser));
    }

    // Token exists but no cached user; fetch profile.
    try {
      final user = await fetchCurrentUser();
      return AuthSession(token: token, user: user);
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await _storage.clearSession();
        return null;
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    await _storage.clearSession();
  }

  Future<AuthSession> _persistSessionFromResponse(
    Map<String, dynamic> response,
  ) async {
    final data = response['data'] as Map<String, dynamic>? ?? {};
    final token = (data['token'] ?? '').toString();
    final userJson = data['user'] as Map<String, dynamic>? ?? {};
    if (token.isEmpty) {
      throw const ApiException('Authentication response missing token.');
    }
    final user = AuthUser.fromJson(userJson);
    await _storage.saveToken(token);
    await _storage.saveUser(user.toJson());
    return AuthSession(token: token, user: user);
  }
}
