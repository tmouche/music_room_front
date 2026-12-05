import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/storage/session_storage.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';

class _FakeAuthRepository extends AuthRepository {
  String email = 'old@example.com';
  int fetchCount = 0;
  Completer<void>? gate;
  bool fail = false;
  int? failStatus;
  bool logoutFails = false;

  Map<String, dynamic> get _user => {
        'id': 'user-1',
        'username': 'user',
        'email': email,
        'email_confirmed': true,
      };

  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async {
    fetchCount++;
    final held = gate;
    gate = null;
    await held?.future;
    if (fail) throw ApiException('offline');
    if (failStatus != null) throw ApiException('User not found', failStatus);
    return _user;
  }

  @override
  Future<void> logout(String refreshToken) async {
    if (logoutFails) throw ApiException('Could not connect to the server, try again later');
  }

  @override
  Future<Map<String, dynamic>?> updatePassword(String current, String next) async =>
      {'access_token': 'access-2', 'refresh_token': 'refresh-2'};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeAuthRepository repo;
  late ProviderContainer container;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    repo = _FakeAuthRepository();
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(repo),
    ]);
    await container.read(authProvider.notifier).login('old@example.com', 'pw');
  });

  tearDown(() => container.dispose());

  String? shownEmail() => container.read(authProvider).user?.email;

  test('shows the address confirmed elsewhere, without the loading flag', () async {
    repo.email = 'new@example.com';
    final refresh = container.read(authProvider.notifier).refreshUser();
    expect(container.read(authProvider).isLoading, isFalse);
    await refresh;
    expect(shownEmail(), 'new@example.com');
  });

  test('an error keeps the profile shown', () async {
    repo.fail = true;
    await container.read(authProvider.notifier).refreshUser();
    expect(shownEmail(), 'old@example.com');
    expect(container.read(authProvider).isAuthenticated, isTrue);
  });

  test('a logout during the refresh is not undone', () async {
    final gate = repo.gate = Completer<void>();
    final refresh = container.read(authProvider.notifier).refreshUser();
    await container.read(authProvider.notifier).logout();
    gate.complete();
    await refresh;
    expect(container.read(authProvider).isAuthenticated, isFalse);
  });

  test('two quick openings send a single request', () async {
    final before = repo.fetchCount;
    final gate = repo.gate = Completer<void>();
    final first = container.read(authProvider.notifier).refreshUser();
    final second = container.read(authProvider.notifier).refreshUser();
    gate.complete();
    await Future.wait([first, second]);
    expect(repo.fetchCount - before, 1);
  });

  test('logging out and in again during the refresh: its answer is dropped', () async {
    final gate = repo.gate = Completer<void>();
    final refresh = container.read(authProvider.notifier).refreshUser();
    await container.read(authProvider.notifier).logout();
    await container.read(authProvider.notifier).login('old@example.com', 'pw');
    repo.email = 'stale@example.com';
    gate.complete();
    await refresh;
    expect(shownEmail(), isNot('stale@example.com'));
  });

  test('a login opens a session, a logout ends it', () async {
    expect(container.read(authProvider).hasSession, isTrue);
    await container.read(authProvider.notifier).logout();
    expect(container.read(authProvider).hasSession, isFalse);
  });

  test('changing the password keeps the session (only the tokens change)', () async {
    final before = container.read(authProvider).sessionId;
    await container.read(authProvider.notifier).updatePassword('old', 'new');
    expect(container.read(authProvider).sessionId, before);
    expect(await SessionStorage.getAccessToken(), 'access-2');
  });

  test('the account is gone (404) on a refresh: the session is cleared', () async {
    repo.failStatus = 404;
    await container.read(authProvider.notifier).refreshUser();
    expect(container.read(authProvider).hasSession, isFalse);
    expect(container.read(authProvider).isAuthenticated, isFalse);
    expect(await SessionStorage.getAccessToken(), isNull);
  });

  test('the account is gone (404) at login: the error says so, no session is kept', () async {
    await container.read(authProvider.notifier).logout();
    repo.failStatus = 404;
    final login = container.read(authProvider.notifier).login('old@example.com', 'pw');
    await expectLater(login, throwsA(isA<ApiException>()
        .having((e) => e.statusCode, 'statusCode', 404)
        .having((e) => e.message, 'message', 'User not found')));
    expect(container.read(authProvider).hasSession, isFalse);
    expect(await SessionStorage.getAccessToken(), isNull);
  });

  test('a failed login (network, 500) does not leave the loading flag on', () async {
    await container.read(authProvider.notifier).logout();
    repo.fail = true;
    final login = container.read(authProvider.notifier).login('old@example.com', 'pw');
    await expectLater(login, throwsA(isA<ApiException>()));
    expect(container.read(authProvider).isLoading, isFalse);
  });

  test('a successful login ends with the loading flag off', () async {
    expect(container.read(authProvider).isLoading, isFalse);
    expect(container.read(authProvider).isAuthenticated, isTrue);
  });

  test('a logout whose request fails still erases both tokens', () async {
    repo.logoutFails = true;
    await expectLater(container.read(authProvider.notifier).logout(), throwsA(isA<ApiException>()));
    expect(container.read(authProvider).isAuthenticated, isFalse);
    expect(await SessionStorage.getAccessToken(), isNull);
    expect(await SessionStorage.getRefreshToken(), isNull);
  });

  test('a logout that succeeds erases both tokens, as before', () async {
    await container.read(authProvider.notifier).logout();
    expect(container.read(authProvider).isAuthenticated, isFalse);
    expect(await SessionStorage.getAccessToken(), isNull);
    expect(await SessionStorage.getRefreshToken(), isNull);
  });

  test('logged out: nothing is requested', () async {
    await container.read(authProvider.notifier).logout();
    final before = repo.fetchCount;
    await container.read(authProvider.notifier).refreshUser();
    expect(repo.fetchCount, before);
  });
}
