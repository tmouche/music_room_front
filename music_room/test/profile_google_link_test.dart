import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/notification/provider.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/screens/profile/widgets/profile_settings_modal.dart';

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({this.linked = false});
  bool linked;
  bool alreadyUsed = false;
  int linkCalls = 0;

  Map<String, dynamic> get _user => {
        'id': 'me', 'username': 'me', 'email': 'me@example.com',
        'email_confirmed': true, 'privacy_level': 'Public',
        'has_password': true, 'google_linked': linked,
      };

  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async => _user;

  @override
  Future<Map<String, dynamic>> linkGoogle({String? idToken}) async {
    linkCalls++;
    if (alreadyUsed) {
      throw ApiException('This Google account is already linked to another user', 409);
    }
    linked = true;
    return _user;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late _FakeAuthRepository repo;
  late ProviderContainer container;

  Future<void> logIn({bool linked = false}) async {
    FlutterSecureStorage.setMockInitialValues({});
    repo = _FakeAuthRepository(linked: linked);
    container = ProviderContainer(overrides: [authRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(container.dispose);
    await container.read(authProvider.notifier).login('me@example.com', 'pw');
  }

  Future<void> showSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: ProfileSettingsModal())),
    ));
    await tester.pump();
  }

  test('linkGoogle updates the user with what the backend answers', () async {
    await logIn();
    expect(container.read(authProvider).user!.googleLinked, isFalse);
    await container.read(authProvider.notifier).linkGoogle();
    expect(container.read(authProvider).user!.googleLinked, isTrue);
  });

  test('a Google account used by someone else: the 409 reaches the caller', () async {
    await logIn();
    repo.alreadyUsed = true;
    await expectLater(
      container.read(authProvider.notifier).linkGoogle(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409)),
    );
    expect(container.read(authProvider).user!.googleLinked, isFalse);
  });

  testWidgets('not linked: the button links, then the section says it is linked', (tester) async {
    await logIn();
    await showSettings(tester);
    expect(find.text('Linked to Google'), findsNothing);
    await tester.tap(find.text('Link Google account'));
    await tester.pumpAndSettle();
    expect(repo.linkCalls, 1);
    expect(find.text('Linked to Google'), findsOneWidget);
    expect(find.text('Link Google account'), findsNothing);
    expect(container.read(notificationProvider)?.title, 'Google account linked');
  });

  testWidgets('already used by someone else: the reason shows, the button stays', (tester) async {
    await logIn();
    repo.alreadyUsed = true;
    await showSettings(tester);
    await tester.tap(find.text('Link Google account'));
    await tester.pumpAndSettle();
    expect(container.read(notificationProvider)?.description,
        'This Google account is already linked to another user');
    expect(find.text('Link Google account'), findsOneWidget);
  });

  testWidgets('already linked: says so, no button', (tester) async {
    await logIn(linked: true);
    await showSettings(tester);
    expect(find.text('Linked to Google'), findsOneWidget);
    expect(find.text('Link Google account'), findsNothing);
  });
}
