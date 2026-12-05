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
  bool failUsername = false;

  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async => {
        'id': '1', 'username': 'old', 'email': 'me@example.com',
        'email_confirmed': true, 'privacy_level': 'Public', 'has_password': true,
      };

  @override
  Future<void> updateUsername(String newUsername) async {
    if (failUsername) throw ApiException('Username already taken', 409);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late _FakeAuthRepository repo;
  late ProviderContainer container;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    repo = _FakeAuthRepository();
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(repo),
    ]);
    await container.read(authProvider.notifier).login('me@example.com', 'pw');
  });

  tearDown(() => container.dispose());

  Future<void> openModal(WidgetTester tester) async {
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Builder(builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              builder: (_) => const ProfileSettingsModal(),
            ),
            child: const Text('open'),
          ),
        )),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSettingsModal), findsOneWidget);
  }

  Future<void> rename(WidgetTester tester) async {
    await tester.enterText(find.widgetWithText(TextField, 'old'), 'new');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('Save closes the modal once everything is saved', (tester) async {
    await openModal(tester);
    await rename(tester);
    expect(find.byType(ProfileSettingsModal), findsNothing);
    expect(container.read(authProvider).user!.username, 'new');
  });

  testWidgets('a failed save keeps the modal open with what was typed', (tester) async {
    repo.failUsername = true;
    await openModal(tester);
    await rename(tester);
    expect(find.byType(ProfileSettingsModal), findsOneWidget);
    expect(find.widgetWithText(TextField, 'new'), findsOneWidget);
  });

  testWidgets("the backend's reason reaches the notification", (tester) async {
    repo.failUsername = true;
    await openModal(tester);
    await rename(tester);
    final notification = container.read(notificationProvider);
    expect(notification?.title, 'Update Username');
    expect(notification?.description, 'Username already taken');
  });
}
