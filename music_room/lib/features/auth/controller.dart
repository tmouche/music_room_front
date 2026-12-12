import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:music_room/core/model/user.dart';
import 'package:music_room/core/network/api_client.dart';
import 'package:music_room/core/storage/session_storage.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/core/utils/logger.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/features/auth/state.dart';

class AuthController extends Notifier<AuthState> {

  late final AuthRepository _repo;

  @override
  AuthState build() {
    _repo = ref.read(authRepositoryProvider);
    ApiClient.onUnauthorized = _handleUnauthorized;
    return const AuthState();
  }

  /// Must stay synchronous: the auth interceptor fires it on an
  /// unrecoverable 401 and does not await it.
  void _handleUnauthorized() {
    logger.warning('Session invalid, clearing local session');
    state = const AuthState();
    unawaited(SessionStorage.clear());
  }

  Future<void>  login(String email, String password) async {
    final Map<String, dynamic> data = await _repo.login(email, password);
    await _storeAuthenticatedSession(data);
  }

  Future<void>  ensureGoogleInitialized() => _repo.ensureGoogleInitialized();

  Stream<String> get googleButtonIdTokens => _repo.googleButtonIdTokens;

  Future<void>  linkGoogle({String? idToken}) async {
    final data = await _repo.linkGoogle(idToken: idToken);
    state = state.copyWith(user: _buildUser(data));
  }

  Future<void>  loginGoogle({String? idToken}) async {
    final Map<String, dynamic> data = await _repo.loginGoogle(idToken: idToken);
    await _storeAuthenticatedSession(data);
  }

  Future<void> _storeAuthenticatedSession(Map<String, dynamic> data) async {
    final accessToken = data['access_token']?.toString();
    final refreshToken = data['refresh_token']?.toString();
    if (
      (accessToken == null || accessToken.isEmpty)
      || (refreshToken == null || refreshToken.isEmpty)
    ) {
      throw ApiException('Authentication response is missing an access token.');
    }

    state = state.copyWith(sessionId: ++_lastSessionId);

    await SessionStorage.saveSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );

    await loadUser();
  }

  int   _lastSessionId = 0;
  bool  _isRefreshingUser = false;

  Future<void>  refreshUser() async {
    final session = state.sessionId;
    if (!state.hasSession || _isRefreshingUser) return;
    _isRefreshingUser = true;
    try {
      final data = await _repo.fetchUser();
      if (state.sessionId != session) return;
      state = state.copyWith(user: _buildUser(Map<String, dynamic>.from(data as Map)));
    } on ApiException catch (e) {
      if (e.statusCode == 404 && state.sessionId == session) _handleUnauthorized();
      logger.debug('User refresh failed: $e');
    } catch (e) {
      logger.debug('User refresh failed: $e');
    } finally {
      _isRefreshingUser = false;
    }
  }

  Future<void>  loadUser() async {
    if (!state.hasSession) {
      logger.error('No session, Operation impossible');
      throw ApiException('No session');
    }
    state = state.copyWith(isLoading: true);
    try {
      final Map<String, dynamic> data;
      try {
        data = await _repo.fetchUser();
      } on ApiException catch (e) {
        if (e.statusCode == 404) _handleUnauthorized();
        rethrow;
      }
      final User user = _buildUser(Map<String, dynamic>.from(data as Map));
      state = state.copyWith(user: user);
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<User>  getUser(String userId) async {
    final response = await _repo.getUser(userId);
    return _buildUser(response);
  }

  User _buildUser(Map<String, dynamic> data) {
    return User(
      id: data['id'],
      username: data['username'],
      email: data['email'],
      emailConfirmed: data['email_confirmed'] ?? false,
      googleLinked: data['google_linked'] == true,
      hasPassword: data['has_password'] != false,
      favoriteGenres: __parseFavoriteGenres(data['favorite_genres']),
      privacyLevel: data['privacy_level']?.toString() ?? 'Friends',
      premiumUser: data['is_subscribed'] ?? false,
      endSubscriptionDate: DateTime.tryParse(data['end_subscription_date']?.toString() ?? ''),
    );
  }

  List<String>? __parseFavoriteGenres(dynamic rawFavoriteGenres) {
    if (rawFavoriteGenres is! List) {
      return null;
    }

    final favoriteGenres = rawFavoriteGenres
        .map((item) => item.toString())
        .where((item) => item.isNotEmpty)
        .toList();

    return favoriteGenres.isEmpty ? null : favoriteGenres;
  }

  Future<void> logout() async {
    final refreshToken = await SessionStorage.getRefreshToken();
    final wasAuthenticated = state.isAuthenticated;
    state = const AuthState();
    try {
      if (wasAuthenticated && refreshToken != null) {
        await _repo.logout(refreshToken);
      }
    } finally {
      await SessionStorage.clear();
    }
  }

  Future<void>  signin(String username, String email, String password) async {
    final Map<String, dynamic> data = await _repo.signin(username, email, password);
    await _storeAuthenticatedSession(Map<String, dynamic>.from(data as Map));
  }

  Future<void>  updateUsername(String newUsername) async {
    await _repo.updateUsername(newUsername);

    User  user = state.user!.copyWith(username: newUsername);
    state = state.copyWith(user: user);
  }

  Future<void>  updateEmail(String newEmail) async {
    final data = await _repo.updateEmail(newEmail);
    if (data != null) state = state.copyWith(user: _buildUser(data));
  }

  Future<void>  updatePassword(String currentPassword, String newPassword) async {
    final data = await _repo.updatePassword(currentPassword, newPassword);

    final accessToken = data?['access_token']?.toString();
    final refreshToken = data?['refresh_token']?.toString();
    if (
      (accessToken == null || accessToken.isEmpty)
      || (refreshToken == null || refreshToken.isEmpty)
    ) {
      logger.warning('Password updated but the response carries no new session');
      return;
    }

    await SessionStorage.saveSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  Future<void>  updateFavoriteGenres(List<String>? favoriteGenres) async {
    await _repo.updateFavoriteGenres(favoriteGenres);

    User  user = state.user!.copyWith(favoriteGenres: favoriteGenres);
    state = state.copyWith(user: user);
  }

  Future<void>  updatePrivacyLevel(String privacyLevel) async {
    await _repo.updatePrivacyLevel(privacyLevel);

    User user = state.user!.copyWith(privacyLevel: privacyLevel);
    state = state.copyWith(user: user);
  }

  Future<void>  sendConfirmationEmail() async {
    await _repo.sendConfirmationEmail();
    state = state.copyWith(isConfirmationEmailSent: true);
  }

  Future<void>  confirmEmail(String token) async {
    await _repo.confirmEmail(token);
    await loadUser();
  }

  Future<void>  subscribe() async {
    final Map<String, dynamic> data = await _repo.enableSubscription();
    state = state.copyWith(user: _buildUser(data));
  }

  Future<void>  forgotPassword(String email) async {
    await _repo.forgotPassword(email);
  }
}
