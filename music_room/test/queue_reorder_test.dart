import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/model/queue_item.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';

QueueItem _item(String id, double position) =>
    QueueItem(id: id, roomId: 'room', trackId: id.codeUnitAt(0), position: position);

class _FakeRoomRepository extends RoomRepository {
  final positions = <String, double>{'A': 0, 'B': 1, 'C': 2};
  final sent = <double>[];
  Completer<void>? gate;
  bool networkDown = false;

  @override
  Future<void> reorderTrack(String roomId, String itemId, double newPosition) async {
    sent.add(newPosition);
    await gate?.future;
    if (networkDown) throw ApiException('Could not connect to the server, try again later');
    final taken = positions.entries.any((e) => e.key != itemId && e.value == newPosition);
    if (taken) {
      throw ApiException('Another track already has this position in the queue', 409);
    }
    positions[itemId] = newPosition;
  }

  @override
  Future<List<QueueItem>> getQueue(String roomId) async {
    final ordered = positions.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    return ordered.map((e) => _item(e.key, e.value)).toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeRoomRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = _FakeRoomRepository();
    container = ProviderContainer(overrides: [roomRepositoryProvider.overrideWithValue(repo)]);
    final controller = container.read(roomProvider.notifier);
    controller.state = controller.state.copyWith(currentRoom: Room(
      id: 'room', name: 'Room', owner: 'me',
      queue: [_item('A', 0), _item('B', 1), _item('C', 2)],
    ));
  });

  tearDown(() => container.dispose());

  List<String> shownQueue() =>
      container.read(roomProvider).currentRoom!.queue.map((item) => item.id).toList();

  test('two quick moves to the top: the second computes from the first', () async {
    final controller = container.read(roomProvider.notifier);
    await controller.onReorderTrack(2, 0);
    await controller.onReorderTrack(1, 0);
    expect(repo.sent, [-1, -2]);
    expect((await repo.getQueue('room')).map((i) => i.id), ['A', 'C', 'B']);
  });

  test('the new order shows as soon as the track is dropped, before the answer', () async {
    final gate = repo.gate = Completer<void>();
    final move = container.read(roomProvider.notifier).onReorderTrack(2, 0);
    await Future<void>.delayed(Duration.zero);
    expect(shownQueue(), ['C', 'A', 'B']);
    gate.complete();
    await move;
    expect(shownQueue(), ['C', 'A', 'B']);
  });

  test('a network error puts the queue back as it was', () async {
    repo.networkDown = true;
    final move = container.read(roomProvider.notifier).onReorderTrack(2, 0);
    await expectLater(move, throwsA(isA<ApiException>()));
    expect(shownQueue(), ['A', 'B', 'C']);
  });

  test('a 409 (queue changed meanwhile) reloads it and says so', () async {
    repo.positions['C'] = -1;
    final move = container.read(roomProvider.notifier).onReorderTrack(1, 0);
    await expectLater(move, throwsA(isA<ApiException>()
        .having((e) => e.message, 'message', 'The queue changed meanwhile, try again.')));
    expect(shownQueue(), ['C', 'A', 'B']);
  });
}
