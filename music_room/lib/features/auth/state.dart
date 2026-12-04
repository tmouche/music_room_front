import 'package:music_room/core/model/user.dart';

class AuthState {
  const AuthState({
    this._sessionId = 0,
    this._user,
    this._isLoading = false,
    this._isConfirmationEmailSent = false,
  });

  /// Which login this state belongs to, `0` when logged out. Not a token:
  /// the access token lives in SessionStorage, where the interceptor keeps it
  /// fresh.
  final int _sessionId;
  final User? _user;
  final bool _isLoading;
  final bool _isConfirmationEmailSent;

  bool get isAuthenticated => _user != null;
  bool get isLoading => _isLoading;
  bool get isConfirmationEmailSent => _isConfirmationEmailSent;
  User? get user => _user;
  int get sessionId => _sessionId;
  bool get hasSession => _sessionId != 0;

  AuthState copyWith({
    int? sessionId,
    User? user,
    bool? isLoading,
    bool? isConfirmationEmailSent,
  }) {
    return AuthState(
      sessionId: sessionId ?? _sessionId,
      user: user ?? _user,
      isLoading: isLoading ?? _isLoading,
      isConfirmationEmailSent: isConfirmationEmailSent ?? _isConfirmationEmailSent,
    );
  }

}