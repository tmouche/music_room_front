import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/notification/provider.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/features/room/controller.dart';
import 'package:music_room/features/room/provider.dart';
import 'package:music_room/screens/rooms/widgets/create_room_modal.dart';

class _UserAuthRepository extends AuthRepository {
  _UserAuthRepository({required this.premium});
  final bool premium;

  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async =>
      {'id': 'me', 'username': 'me', 'email': 'me@example.com', 'is_subscribed': premium};
}

class _RecordingRoomController extends RoomController {
  _RecordingRoomController({required this.createFails});
  final bool createFails;
  int privatized = 0;

  @override
  Future<void> onCreateRoom() async {
    if (createFails) throw ApiException('Could not connect to the server, try again later');
  }

  @override
  Future<void> onPrivatizeRoom() async => privatized++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  late ProviderContainer container;
  late _RecordingRoomController rooms;

  Future<void> setUpWith({required bool premium, required bool createFails}) async {
    FlutterSecureStorage.setMockInitialValues({});
    rooms = _RecordingRoomController(createFails: createFails);
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(_UserAuthRepository(premium: premium)),
      roomProvider.overrideWith(() => rooms),
    ]);
    addTearDown(container.dispose);
    await container.read(authProvider.notifier).login('me@example.com', 'pw');
  }

  Future<void> create(WidgetTester tester, {required String visibility}) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => showModalBottomSheet(context: context, builder: (_) => const CreateRoomModal()),
          child: const Text('open'),
        ),
      )),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(visibility));
    await tester.pump();
    await tester.tap(find.text('Create Room'));
    await tester.pumpAndSettle();
  }

  bool modalOpen() => find.byType(CreateRoomModal).evaluate().isNotEmpty;

  testWidgets('creation fails: no privatize, one error, the modal stays open', (tester) async {
    await setUpWith(premium: true, createFails: true);
    await create(tester, visibility: 'Private');
    expect(rooms.privatized, 0);
    expect(container.read(notificationProvider)?.title, 'Create Room');
    expect(modalOpen(), isTrue);
  });

  testWidgets('created, subscriber, Private: privatized, the modal closes', (tester) async {
    await setUpWith(premium: true, createFails: false);
    await create(tester, visibility: 'Private');
    expect(rooms.privatized, 1);
    expect(modalOpen(), isFalse);
  });

  testWidgets('created, not a subscriber, Private: the premium hint, the modal closes', (tester) async {
    await setUpWith(premium: false, createFails: false);
    await create(tester, visibility: 'Private');
    expect(rooms.privatized, 0);
    expect(container.read(notificationProvider)?.title, 'To Privatize a Room');
    expect(modalOpen(), isFalse);
  });

  testWidgets('created, Public: nothing else, the modal closes', (tester) async {
    await setUpWith(premium: true, createFails: false);
    await create(tester, visibility: 'Public');
    expect(rooms.privatized, 0);
    expect(container.read(notificationProvider), isNull);
    expect(modalOpen(), isFalse);
  });
}
