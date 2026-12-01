import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/model/user.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';

/// Answers `GET /users/me` with [me], as the backend does.
class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository(this.me);
  final Map<String, dynamic> me;

  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async => me;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<User> loggedInAs(Map<String, dynamic> me) async {
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository(me)),
    ]);
    addTearDown(container.dispose);
    await container.read(authProvider.notifier).login('a@b.c', 'pw');
    return container.read(authProvider).user!;
  }

  // Copied from a real GET /users/me of the local backend.
  final passwordAccount = {
    'id': '5b0e…', 'username': 'pw2', 'email': 'pw2@example.com',
    'email_confirmed': false, 'favorite_genres': <String>[],
    'privacy_level': 'Public', 'is_subscribed': false,
    'end_subscription_date': null, 'google_linked': false, 'has_password': true,
  };

  test('an email/password account keeps the password form', () async {
    final user = await loggedInAs(passwordAccount);
    expect(user.hasPassword, isTrue);
    expect(user.googleLinked, isFalse);
    expect(user.endSubscriptionDate, isNull);
  });

  test('a Google-only account has no password to change', () async {
    final user = await loggedInAs({
      ...passwordAccount, 'google_linked': true, 'has_password': false,
    });
    expect(user.hasPassword, isFalse);
    expect(user.googleLinked, isTrue);
  });

  test('the end of the subscription is read', () async {
    final user = await loggedInAs({
      ...passwordAccount, 'is_subscribed': true,
      'end_subscription_date': '2026-12-31T23:00:00Z',
    });
    expect(user.premiumUser, isTrue);
    expect(user.endSubscriptionDate, DateTime.utc(2026, 12, 31, 23));
  });

  test('fields absent (mock, other profile) keep the old behaviour', () async {
    final user = await loggedInAs({
      'id': '1', 'username': 'dev', 'email': 'dev@example.com', 'google_id': null,
    });
    expect(user.hasPassword, isTrue);
    expect(user.googleLinked, isFalse);
  });
}
