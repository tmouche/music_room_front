import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/model/user.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/core/model/friend.dart';
import 'package:music_room/features/friend/impl_repository.dart';
import 'package:music_room/features/friend/provider.dart';
import 'package:music_room/screens/profile/other_profile.dart';
import 'package:music_room/screens/profile/profile.dart';

const _longName = 'a-really-really-long-username-that-goes-on';
const _longEmail = 'a.really.really.long.address@some-long-domain.example.com';

class _LongNameAuthRepository extends AuthRepository {
  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async => {
        'id': 'me', 'username': _longName, 'email': _longEmail,
        'email_confirmed': true, 'is_subscribed': true,
      };
}

/// No friends, answered at once (the mock's latency leaves a timer pending).
class _NoFriendsRepository extends FriendRepository {
  @override
  Future<List<Friend>> getFriends(String myId) async => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late ProviderContainer container;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(_LongNameAuthRepository()),
      friendRepositoryProvider.overrideWithValue(_NoFriendsRepository()),
    ]);
    await container.read(authProvider.notifier).login('me@example.com', 'pw');
  });

  tearDown(() => container.dispose());

  /// Renders [page] at a phone width and returns the layout errors raised by
  /// [file]. Only that file is looked at: the test font draws every letter as
  /// a full square, far wider than the app's, so other titles overflow in
  /// tests only.
  Future<List<String>> overflowsIn(WidgetTester tester, Widget page, String file) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final errors = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details.toString());
    addTearDown(() => FlutterError.onError = previous);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => page)]),
      ),
    ));
    await tester.pump();
    FlutterError.onError = previous;
    return errors.where((e) => e.contains('overflowed') && e.contains('/$file:')).toList();
  }

  testWidgets('own profile: a long name and email do not overflow', (tester) async {
    expect(await overflowsIn(tester, const ProfilePage(), 'screens/profile/profile.dart'), isEmpty);
    expect(find.text(_longName), findsOneWidget);
  });

  testWidgets("another user's profile: a long name and email do not overflow", (tester) async {
    final page = OtherProfile(user: User(id: 'other', username: _longName, email: _longEmail));
    expect(await overflowsIn(tester, page, 'screens/profile/other_profile.dart'), isEmpty);
    expect(find.text(_longName), findsOneWidget);
  });
}
