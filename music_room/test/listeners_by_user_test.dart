import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/model/room_user.dart';
import 'package:music_room/features/auth/impl_repository.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/screens/room/widgets/listeners_list.dart';

class _OwnerAuthRepository extends AuthRepository {
  @override
  Future<Map<String, dynamic>> login(String email, String password) async =>
      {'access_token': 'access', 'refresh_token': 'refresh'};

  @override
  Future<Map<String, dynamic>> fetchUser() async =>
      {'id': 'owner', 'username': 'owner', 'email': 'owner@example.com'};
}

/// The user_list of a room where `guest` is connected from two devices.
final _listeners = [
  RoomUser(id: 'guest', username: 'guest', connectionId: 'c-firefox', deviceName: 'Firefox'),
  RoomUser(id: 'guest', username: 'guest', connectionId: 'c-pixel', deviceName: 'Pixel 8'),
  RoomUser(id: 'owner', username: 'owner', connectionId: 'c-owner', deviceName: 'Linux'),
];

Room _room({String? delegate}) => Room(
      id: 'room',
      name: 'Room',
      owner: 'owner',
      listeners: _listeners,
      delegateConnectionId: delegate,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Room', () {
    test('counts people, not devices', () {
      expect(_room().listeners.length, 3);
      expect(_room().people, 2);
    });

    test('groups the devices of each user, in the server order', () {
      final groups = _room().listenersByUser;
      expect(groups.map((devices) => devices.first.id), ['guest', 'owner']);
      expect(groups.first.map((d) => d.deviceName), ['Firefox', 'Pixel 8']);
    });
  });

  group('ListenersList, seen by the owner', () {
    late ProviderContainer container;

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues({});
      container = ProviderContainer(overrides: [
        authRepositoryProvider.overrideWithValue(_OwnerAuthRepository()),
      ]);
      await container.read(authProvider.notifier).login('owner@example.com', 'pw');
    });

    tearDown(() => container.dispose());

    Future<void> show(WidgetTester tester, Room room) async {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: ListenersList(room: room))),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('one card per person, with all their devices', (tester) async {
      await show(tester, _room());
      expect(find.byType(ListenerCard), findsNWidgets(2));
      expect(find.text('2 listeners'), findsOneWidget);
      expect(find.text('Firefox · Pixel 8'), findsOneWidget);
    });

    testWidgets('the owner picks which device of the guest gets control', (tester) async {
      await show(tester, _room());
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      expect(find.text('Give control — Firefox'), findsOneWidget);
      expect(find.text('Give control — Pixel 8'), findsOneWidget);
    });

    testWidgets('no overflow at 342 px with control given and long names', (tester) async {
      tester.view.physicalSize = const Size(342, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await show(tester, Room(
        id: 'room',
        name: 'Room',
        owner: 'owner',
        delegateConnectionId: 'c-long',
        listeners: [
          RoomUser(id: 'guest', username: 'a-rather-long-username', connectionId: 'c-long', deviceName: 'Samsung Galaxy S24 Ultra'),
          RoomUser(id: 'guest', username: 'a-rather-long-username', connectionId: 'c-other', deviceName: 'Firefox on Linux'),
          RoomUser(id: 'owner', username: 'owner', connectionId: 'c-owner', deviceName: 'Linux'),
        ],
      ));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a guest with one delegated device: take back control', (tester) async {
      await show(tester, _room(delegate: 'c-pixel'));
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      expect(find.text('Take back control'), findsOneWidget);
      expect(find.textContaining('Give control'), findsNothing);
    });
  });
}
