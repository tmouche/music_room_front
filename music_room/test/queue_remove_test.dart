import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:music_room/core/model/queue_item.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/model/track.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';
import 'package:music_room/screens/room/widgets/tracks_list.dart';

QueueItem _item(String id, double position) => QueueItem(
      id: id,
      roomId: 'room',
      trackId: id.codeUnitAt(0),
      position: position,
      track: Track(id: id.codeUnitAt(0), title: 'Song $id', artist: 'Artist', duration: const Duration(minutes: 3)),
    );

class _FakeRoomRepository extends RoomRepository {
  final server = <String>['A', 'B', 'C'];
  final removed = <String>[];
  Completer<void>? gate;
  ApiException? failure;

  @override
  Future<void> removeTrack(String roomId, String itemId) async {
    removed.add(itemId);
    await gate?.future;
    if (failure != null) throw failure!;
    server.remove(itemId);
  }

  @override
  Future<List<QueueItem>> getQueue(String roomId) async =>
      [for (final (i, id) in server.indexed) _item(id, i.toDouble())];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late _FakeRoomRepository repo;
  late ProviderContainer container;

  Room room({bool licensed = false}) => Room(
        id: 'room',
        name: 'Room',
        owner: 'owner',
        isLicensed: licensed,
        queue: [_item('A', 0), _item('B', 1), _item('C', 2)],
      );

  setUp(() {
    repo = _FakeRoomRepository();
    container = ProviderContainer(overrides: [roomRepositoryProvider.overrideWithValue(repo)]);
  });

  tearDown(() => container.dispose());

  void enter(Room r) {
    final rooms = container.read(roomProvider.notifier);
    rooms.state = rooms.state.copyWith(currentRoom: r);
  }

  List<String> shown() => container.read(roomProvider).currentRoom!.queue.map((i) => i.id).toList();
  QueueItem itemB() => container.read(roomProvider).currentRoom!.queue[1];

  test('the track leaves the list before the server answers', () async {
    enter(room());
    final gate = repo.gate = Completer<void>();
    final removal = container.read(roomProvider.notifier).onRemoveTrack(itemB());
    await Future<void>.delayed(Duration.zero);
    expect(shown(), ['A', 'C']);
    expect(repo.removed, ['B']);
    gate.complete();
    await removal;
    expect(shown(), ['A', 'C']);
  });

  test('a network error puts it back', () async {
    enter(room());
    repo.failure = ApiException('Could not connect to the server, try again later');
    await expectLater(container.read(roomProvider.notifier).onRemoveTrack(itemB()), throwsA(isA<ApiException>()));
    expect(shown(), ['A', 'B', 'C']);
  });

  test('already gone on the server (404): the queue is reloaded instead', () async {
    enter(room());
    repo.server.remove('B');
    repo.failure = ApiException('This track is no longer in the queue', 404);
    await expectLater(container.read(roomProvider.notifier).onRemoveTrack(itemB()), throwsA(isA<ApiException>()));
    expect(shown(), ['A', 'C']);
  });

  group('the remove button', () {
    Future<void> showList(WidgetTester tester, Room r) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      enter(r);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: SizedBox(
          height: 700,
          child: Consumer(builder: (_, ref, _) => TracksList(room: ref.watch(roomProvider).currentRoom!)),
        ))),
      ));
      await tester.pump();
    }

    testWidgets('anyone who may edit the queue sees it (no license mode)', (tester) async {
      await showList(tester, room());
      expect(find.byIcon(CupertinoIcons.xmark), findsNWidgets(3));
    });

    testWidgets('license mode, no license: hidden, as the Add button', (tester) async {
      await showList(tester, room(licensed: true));
      expect(find.byIcon(CupertinoIcons.xmark), findsNothing);
    });

    testWidgets('tapping it removes that track', (tester) async {
      await showList(tester, room());
      await tester.tap(find.byIcon(CupertinoIcons.xmark).at(1));
      await tester.pump();
      await tester.pump();
      expect(repo.removed, ['B']);
      expect(find.text('Song B'), findsNothing);
    });
  });
}
