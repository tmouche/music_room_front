import 'package:music_room/core/network/api_client.dart';
import 'package:music_room/core/network/api_path.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/core/utils/logger.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthRepository {
  AuthRepository();

  static Future<void>? _googleInit;

  Future<void> ensureGoogleInitialized() async {
    const clientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
    if (clientId.isEmpty) {
      throw ApiException('Google sign-in is not configured.');
    }
    try {
      await (_googleInit ??= GoogleSignIn.instance.initialize(
        clientId: kIsWeb ? clientId : null,
        serverClientId: kIsWeb ? null : clientId,
      ));
    } catch (e) {
      _googleInit = null;
      rethrow;
    }
  }

  Stream<String> get googleButtonIdTokens => GoogleSignIn.instance.authenticationEvents
    .map((event) => switch (event) {
      GoogleSignInAuthenticationEventSignIn(:final user) => user.authentication.idToken,
      GoogleSignInAuthenticationEventSignOut() => null,
    })
    .where((idToken) => idToken != null)
    .cast<String>();

  Future<String> _googleIdToken() async {
    if (kIsWeb) {
      throw ApiException('Use the Google button to sign in with Google.');
    }
    await ensureGoogleInitialized();
    final GoogleSignInAccount account = await GoogleSignIn.instance
      .authenticate(scopeHint: ['email', 'profile']);
    final String? idToken = account.authentication.idToken;
    if (idToken == null) {
      logger.error('Google token is missing.');
      throw ApiException('No Auth Token');
    }
    return idToken;
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    final data = await ApiClient.post(
      ApiPath.authLogin,
      body: {'email': email, 'password': password},
    );
    if (data == null) {
      logger.error('Authentication response is missing.');
      throw ServerException();
    }
    return data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>>  getUser(String userId) async {
    final data = await ApiClient.get(ApiPath.usersGet(userId));
    return data;
  }

  Future<Map<String, dynamic>>  fetchUser() async {
    final data = await ApiClient.get(ApiPath.userMe);
    if (data == null) {
      logger.error('User response is missing.');
      throw ApiException('No response data');
    }
    return data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> loginGoogle({String? idToken}) async {
    try {
      final token = idToken ?? await _googleIdToken();
      final data = await ApiClient.post(
        ApiPath.authGoogleLogin,
        body: {'id_token': token},
      );
      if (data == null) {
        logger.error('Authentication response is missing.');
        throw ApiException('No response data');
      }
      return data;
    } on ApiException {
      rethrow;
    } catch (e) {
      logger.error('Google Login failed', error: e);
      throw ApiException('Google Authentification Operation failed');
    }
  }
  
  Future<Map<String, dynamic>> linkGoogle({String? idToken}) async {
    try {
      final token = idToken ?? await _googleIdToken();
      final data = await ApiClient.post(
        ApiPath.userGoogleLink,
        body: {'id_token': token},
      );
      return Map<String, dynamic>.from(data as Map);
    } on ApiException {
      rethrow;
    } catch (e) {
      logger.error('Linking the Google account failed', error: e);
      throw ApiException('Could not link the Google account.');
    }
  }

  Future<void> logout(String refreshToken) async {
    try {
      await ApiClient.post(
        ApiPath.authLogout,
        body: {'refresh_token': refreshToken},
      );
    } catch (e) {
      logger.error('Server logout failed', error: e);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> signin(String username, String email, String password) async {
      final data = await ApiClient.post(
        ApiPath.authRegister,
        body: {'username': username, 'email': email, 'password': password},
      );
      if (data == null) {
        logger.error('Register response is missing');
        throw ServerException();
      }
      return data as Map<String, dynamic>;
  }

  Future<void> updateUsername(String newUsername) async {
    try {
      await ApiClient.patch(
        ApiPath.userUsernameUpdate,
        body: {'username': newUsername}
      );
    } catch (e) {
      logger.error('Failed to update user Username', error: e);
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> updateEmail(String newEmail) async {
    try {
      final data = await ApiClient.patch(
        ApiPath.userEmailUpdate,
        body: {'new_email': newEmail}
      );
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (e) {
      logger.error('Failed to update user Email', error: e);
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> updatePassword(String currentPassword, String newPassword) async {
    try {
      final data = await ApiClient.patch(
        ApiPath.userPasswordUpdate,
        body: {'current_password': currentPassword, 'new_password': newPassword},
      );
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (e) {
      logger.error('Failed to update user Password', error: e);
      rethrow;
    }
  }

  Future<void> updateFavoriteGenres(List<String>? favoriteGenres) async {
    try {
      await ApiClient.patch(
        ApiPath.userFavoriteGenreUpdate,
        body: {'favorite_genres': favoriteGenres}
      );
    } catch (e) {
      logger.error('Failed to update user Favorite Genres', error: e);
      rethrow;
    }
  }

  Future<void> updatePrivacyLevel(String privacyLevel) async {
    try {
      await ApiClient.patch(
        ApiPath.userPrivacyUpdate,
        body: {'privacy_level': privacyLevel}
      );
    } catch (e) {
      logger.error('Failed to update user Privacy Level', error: e);
      rethrow;
    }
  }

  Future<void>  sendConfirmationEmail() async {
    try {
      await ApiClient.post(ApiPath.userConfirmationEmailSend);
    } catch (e) {
      logger.error('Failed to send confirmation email', error: e);
      rethrow;
    }
  }

  Future<void>  confirmEmail(String token) async {
    await ApiClient.patch(ApiPath.authEmailConfirm, body: {'token': token});
  }

  Future<Map<String, dynamic>>  enableSubscription() async {
    final data = await ApiClient.post(ApiPath.userSubscription);
    return data as Map<String, dynamic>;
  }

  Future<void> forgotPassword(String email) async {
    try {
      await ApiClient.post(ApiPath.authPasswordForgot, body: {'email': email});
    } catch (e) {
      logger.error('Failed to reseting password', error: e);
      rethrow;
    }
  }
}
