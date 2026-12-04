import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/model/track.dart';
import 'package:music_room/features/hifi/controller.dart';
import 'package:music_room/features/hifi/provider.dart';
import 'package:music_room/features/hifi/state.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';
import 'package:music_room/screens/room/room.dart';
import 'package:music_room/screens/room/widgets/room_cover.dart';

Track _track(String title) => Track(
      id: title.hashCode,
      title: title,
      artist: '$title artist',
      duration: const Duration(minutes: 3),
    );

Room _room({Track? nowPlaying, Track? currentTrack}) => Room(
      id: 'room-1',
      name: 'Room',
      owner: 'owner',
      nowPlaying: nowPlaying,
      currentTrack: currentTrack,
    );

class _SilentHifiController extends HifiController {
  @override
  HifiState build() => HifiState();
}

class _FakeRoomRepository extends RoomRepository {
  _FakeRoomRepository(this.fresh);
  final Room fresh;
  int gets = 0;

  @override
  Future<Room> getRoom(String roomId) async {
    gets++;
    return fresh;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  ProviderContainer containerWith(RoomRepository repo) {
    final container = ProviderContainer(overrides: [
      roomRepositoryProvider.overrideWithValue(repo),
      hifiProvider.overrideWith(_SilentHifiController.new),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  void enter(ProviderContainer container, Room room) {
    final rooms = container.read(roomProvider.notifier);
    rooms.state = rooms.state.copyWith(currentRoom: room);
  }

  Future<void> pump(WidgetTester tester, ProviderContainer container, Widget child) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: child))]),
      ),
    ));
    await tester.pump();
  }

  group('RoomCover', () {
    Widget cover(Room room) => Column(children: [RoomCover(room: room)]);

    testWidgets('outside the room: the track the list says is playing', (tester) async {
      final container = containerWith(_FakeRoomRepository(_room()));
      await pump(tester, container, cover(_room(nowPlaying: _track('Starburster'))));
      expect(find.text('Starburster'), findsWidgets);
      expect(find.text('Starburster artist'), findsWidgets);
    });

    testWidgets('in the room with nothing playing: not the old track of the list', (tester) async {
      final container = containerWith(_FakeRoomRepository(_room()));
      final room = _room(nowPlaying: _track('Old song'));
      enter(container, room);
      await pump(tester, container, cover(room));
      expect(find.text('Old song'), findsNothing);
      expect(find.text('Owner is choosing...'), findsWidgets);
    });

    testWidgets('in the room: the track of the WebSocket, as before', (tester) async {
      final container = containerWith(_FakeRoomRepository(_room()));
      final room = _room(nowPlaying: _track('Old song'), currentTrack: _track('Live song'));
      enter(container, room);
      await pump(tester, container, cover(room));
      expect(find.text('Live song'), findsWidgets);
      expect(find.text('Old song'), findsNothing);
    });
  });

  group('RoomPage', () {
    testWidgets('outside the room: reloaded on open, the fresh track shows', (tester) async {
      final repo = _FakeRoomRepository(_room(nowPlaying: _track('Fresh song')));
      final container = containerWith(repo);
      await pump(tester, container, RoomPage(room: _room(nowPlaying: _track('Stale song'))));
      await tester.pump();
      expect(repo.gets, 1);
      expect(find.text('Fresh song'), findsWidgets);
      expect(find.text('Stale song'), findsNothing);
    });

    testWidgets('outside the room: no UP NEXT card', (tester) async {
      final container = containerWith(_FakeRoomRepository(_room()));
      await pump(tester, container, RoomPage(room: _room()));
      expect(find.text('Join to listen music'), findsOneWidget);
      expect(find.text('UP NEXT'), findsNothing);
    });

    testWidgets('outside the room: the Join button keeps a normal height', (tester) async {
      final container = containerWith(_FakeRoomRepository(_room()));
      await pump(tester, container, RoomPage(room: _room()));
      final button = find.ancestor(of: find.text('Join to listen music'), matching: find.byType(TextButton));
      expect(tester.getSize(button).height, 60);
    });

    testWidgets('in the room as a listener: the UP NEXT card is still there', (tester) async {
      final container = containerWith(_FakeRoomRepository(_room()));
      final room = _room();
      enter(container, room);
      await pump(tester, container, RoomPage(room: room));
      expect(find.text('UP NEXT'), findsOneWidget);
    });

    testWidgets('in the room: no reload, the WebSocket keeps it up to date', (tester) async {
      final repo = _FakeRoomRepository(_room());
      final container = containerWith(repo);
      final room = _room(currentTrack: _track('Live song'));
      enter(container, room);
      await pump(tester, container, RoomPage(room: room));
      expect(repo.gets, 0);
    });
  });
}
