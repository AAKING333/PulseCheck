import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/config.dart';
import '../../../core/secure_storage.dart';
import 'auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

enum AuthStatus { unauthenticated, authenticating, authenticated, error }

class AuthState {
  final AuthStatus status;
  final AuthUser? user;
  final String? message;
  final String apiBaseUrl;

  const AuthState({
    required this.status,
    this.user,
    this.message,
    required this.apiBaseUrl,
  });

  factory AuthState.initial() => const AuthState(
        status: AuthStatus.unauthenticated,
        apiBaseUrl: AppConfig.apiBaseUrl,
      );

  bool get isLoading => status == AuthStatus.authenticating;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    String? message,
    String? apiBaseUrl,
    bool clearMessage = false,
    bool clearUser = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      message: clearMessage ? null : (message ?? this.message),
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  final SecureStorage _storage = const SecureStorage();
  late final AuthRepository _repo;

  @override
  AuthState build() {
    _repo = ref.read(authRepositoryProvider);
    return AuthState.initial();
  }

  Future<void> loadApiBaseUrl() async {
    final saved = await _storage.readApiBaseUrl();
    if (saved == null || saved.trim().isEmpty) {
      ApiClient.resetSharedBaseUrl(AppConfig.apiBaseUrl);
      state = state.copyWith(apiBaseUrl: AppConfig.apiBaseUrl);
      return;
    }
    try {
      final normalized = AppConfig.normalizeApiBaseUrl(saved);
      ApiClient.resetSharedBaseUrl(normalized);
      state = state.copyWith(apiBaseUrl: normalized);
    } catch (_) {
      ApiClient.resetSharedBaseUrl(AppConfig.apiBaseUrl);
      state = state.copyWith(apiBaseUrl: AppConfig.apiBaseUrl);
    }
  }

  Future<void> updateApiBaseUrl(String value) async {
    final normalized = AppConfig.normalizeApiBaseUrl(value);
    await ApiClient.persistSharedBaseUrl(_storage, normalized);
    state = state.copyWith(apiBaseUrl: normalized, clearMessage: true);
  }

  Future<void> resetApiBaseUrl() async {
    await ApiClient.clearSavedBaseUrl(_storage);
    state = state.copyWith(apiBaseUrl: AppConfig.apiBaseUrl, clearMessage: true);
  }

  Future<void> restoreSession() async {
    try {
      await loadApiBaseUrl();
      final session = await _repo.restoreSession();
      if (session == null) {
        state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true, clearMessage: true);
        return;
      }
      state = state.copyWith(status: AuthStatus.authenticated, user: session.user, clearMessage: true);
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await _repo.logout();
        state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true, clearMessage: true);
      } else {
        // Keep user on login screen but show a friendly error for transient issues.
        state = state.copyWith(status: AuthStatus.error, message: e.message, clearUser: true);
      }
    } catch (_) {
      state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true, clearMessage: true);
    }
  }

  Future<void> login({required String email, required String password}) async {
    state = state.copyWith(status: AuthStatus.authenticating, clearMessage: true);
    try {
      final session = await _repo.login(email: email, password: password);
      state = state.copyWith(status: AuthStatus.authenticated, user: session.user, clearMessage: true);
    } on ApiException catch (e) {
      state = state.copyWith(status: AuthStatus.error, message: e.message, clearUser: true);
    } catch (_) {
      state = state.copyWith(status: AuthStatus.error, message: 'Sign in failed. Please try again.', clearUser: true);
    }
  }

  Future<void> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    state = state.copyWith(status: AuthStatus.authenticating, clearMessage: true);
    try {
      final session = await _repo.register(email: email, password: password, displayName: displayName);
      state = state.copyWith(status: AuthStatus.authenticated, user: session.user, clearMessage: true);
    } on ApiException catch (e) {
      state = state.copyWith(status: AuthStatus.error, message: e.message, clearUser: true);
    } catch (_) {
      state = state.copyWith(status: AuthStatus.error, message: 'Registration failed. Please try again.', clearUser: true);
    }
  }

  Future<void> logout() async {
    await _repo.logout();
    state = state.copyWith(status: AuthStatus.unauthenticated, clearUser: true, clearMessage: true);
  }

  void clearError() {
    if (state.status == AuthStatus.error) {
      state = state.copyWith(status: AuthStatus.unauthenticated, clearMessage: true);
    } else {
      state = state.copyWith(clearMessage: true);
    }
  }
}
