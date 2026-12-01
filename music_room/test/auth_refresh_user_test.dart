import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';

/// `GET /users/me` as the backend answers it, with a controllable delay.
class _FakeAuthRepository extends AuthRepository {
  String email = 'old@example.com';
  int fetchCount = 0;
  Completer<void>? gate;
  bool fail = false;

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
    await gate?.future;
    if (fail) throw ApiException('offline');
    return _user;
  }

  @override
  Future<void> logout(String refreshToken) async {}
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
    repo.gate = Completer<void>();
    final refresh = container.read(authProvider.notifier).refreshUser();
    await container.read(authProvider.notifier).logout();
    repo.gate!.complete();
    await refresh;
    expect(container.read(authProvider).isAuthenticated, isFalse);
  });

  test('two quick openings send a single request', () async {
    final before = repo.fetchCount;
    repo.gate = Completer<void>();
    final first = container.read(authProvider.notifier).refreshUser();
    final second = container.read(authProvider.notifier).refreshUser();
    repo.gate!.complete();
    await Future.wait([first, second]);
    expect(repo.fetchCount - before, 1);
  });

  test('logged out: nothing is requested', () async {
    await container.read(authProvider.notifier).logout();
    final before = repo.fetchCount;
    await container.read(authProvider.notifier).refreshUser();
    expect(repo.fetchCount, before);
  });
}
