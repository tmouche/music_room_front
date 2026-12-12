import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:music_room/core/notification/provider.dart';
import 'package:music_room/core/utils/busy_notifier.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/widgets/google/google_web_sign_in.dart';

final _busyProvider = NotifierProvider.autoDispose<BusyNotifier, bool>(BusyNotifier.new);

class _FakeGoogleAuthRepository extends AuthRepository {
  final tokens = StreamController<String>.broadcast();
  final sentTokens = <String?>[];
  bool backendRefuses = false;

  @override
  Future<void> ensureGoogleInitialized() async =>
      throw ApiException('Google sign-in is not configured.');

  @override
  Stream<String> get googleButtonIdTokens => tokens.stream;

  @override
  Future<Map<String, dynamic>> loginGoogle({String? idToken}) async {
    sentTokens.add(idToken);
    if (backendRefuses) throw ApiException('This Google account has no verified email address', 401);
    return {'access_token': 'access', 'refresh_token': 'refresh'};
  }

  @override
  Future<Map<String, dynamic>> fetchUser() async =>
      {'id': 'me', 'username': 'me', 'email': 'me@example.com'};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late _FakeGoogleAuthRepository repo;
  late ProviderContainer container;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    repo = _FakeGoogleAuthRepository();
    container = ProviderContainer(overrides: [authRepositoryProvider.overrideWithValue(repo)]);
  });

  tearDown(() {
    repo.tokens.close();
    container.dispose();
  });

  test('loginGoogle hands the web token to the backend and opens a session', () async {
    await container.read(authProvider.notifier).loginGoogle(idToken: 'web-token');
    expect(repo.sentTokens, ['web-token']);
    expect(container.read(authProvider).isAuthenticated, isTrue);
  });

  test('loginGoogle without a token (mobile) lets the repository run the flow', () async {
    await container.read(authProvider.notifier).loginGoogle();
    expect(repo.sentTokens, [null]);
  });

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Scaffold(body: GoogleWebSignIn(
        busyProvider: _busyProvider,
        label: 'Google sign in',
        onIdToken: (idToken) => container.read(authProvider.notifier).loginGoogle(idToken: idToken),
      ))),
    ));
    await tester.pump();
  }

  testWidgets('Google not configured: says so instead of a broken button', (tester) async {
    await show(tester);
    expect(find.text('Google sign-in is not configured.'), findsOneWidget);
  });

  testWidgets('a token from Google\'s button logs in', (tester) async {
    await show(tester);
    repo.tokens.add('from-button');
    await tester.pump();
    await tester.pump();
    expect(repo.sentTokens, ['from-button']);
    expect(container.read(authProvider).isAuthenticated, isTrue);
  });

  testWidgets('the backend refuses: its reason is notified', (tester) async {
    repo.backendRefuses = true;
    await show(tester);
    repo.tokens.add('from-button');
    await tester.pump();
    await tester.pump();
    expect(container.read(notificationProvider)?.description, 'This Google account has no verified email address');
  });

  testWidgets('closing Google\'s popup is not reported as an error', (tester) async {
    await show(tester);
    repo.tokens.addError(const GoogleSignInException(code: GoogleSignInExceptionCode.canceled));
    await tester.pump();
    expect(container.read(notificationProvider), isNull);
  });

  testWidgets('another Google failure is reported', (tester) async {
    await show(tester);
    repo.tokens.addError(const GoogleSignInException(code: GoogleSignInExceptionCode.unknownError));
    await tester.pump();
    expect(container.read(notificationProvider)?.description, 'Google sign-in failed.');
  });
}
