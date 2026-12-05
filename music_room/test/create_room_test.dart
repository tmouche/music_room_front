import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/model/track.dart';
import 'package:music_room/features/hifi/controller.dart';
import 'package:music_room/features/hifi/provider.dart';
import 'package:music_room/features/hifi/state.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';

final _log = <String>[];

class _RecordingHifiController extends HifiController {
  @override
  HifiState build() => HifiState();

  @override
  Future<void> stopTrack() async => _log.add('stop audio');
}

class _FakeRoomRepository extends RoomRepository {
  final created = Room(id: 'new-room', name: 'New room', owner: 'me');

  @override
  Future<Room> createRoom() async {
    _log.add('create room');
    return created;
  }

  @override
  Future<Room> getRoom(String roomId) async => created;

  @override
  Future<List<Room>> refreshRooms() async {
    _log.add('refresh list');
    return [created];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;

  final oldRoom = Room(
    id: 'old-room',
    name: 'Old room',
    owner: 'someone',
    currentTrack: Track(id: 1, title: 'Old song', artist: 'Old artist', duration: const Duration(minutes: 3)),
  );

  setUp(() {
    _log.clear();
    FlutterSecureStorage.setMockInitialValues({});
    container = ProviderContainer(overrides: [
      roomRepositoryProvider.overrideWithValue(_FakeRoomRepository()),
      hifiProvider.overrideWith(_RecordingHifiController.new),
    ]);
  });

  tearDown(() => container.dispose());

  void inRoom(Room room) {
    final rooms = container.read(roomProvider.notifier);
    rooms.state = rooms.state.copyWith(currentRoom: room, availableRooms: [room]);
  }

  test('from a room playing music: the audio stops before the room is created', () async {
    inRoom(oldRoom);
    await container.read(roomProvider.notifier).onCreateRoom();
    expect(_log.indexOf('stop audio'), isNonNegative);
    expect(_log.indexOf('stop audio'), lessThan(_log.indexOf('create room')));
    expect(container.read(roomProvider).currentRoom?.id, 'new-room');
  });

  test('the old room leaves the list, the new one is in it', () async {
    inRoom(oldRoom);
    await container.read(roomProvider.notifier).onCreateRoom();
    final listed = container.read(roomProvider).availableRooms.map((room) => room.id);
    expect(listed, ['new-room']);
  });

  test('the list is reloaded once, after the creation', () async {
    inRoom(oldRoom);
    await container.read(roomProvider.notifier).onCreateRoom();
    await Future<void>.delayed(Duration.zero);
    expect(_log.where((entry) => entry == 'refresh list').length, 1);
    expect(_log.indexOf('refresh list'), greaterThan(_log.indexOf('create room')));
  });

  test('from no room: created and joined as before, nothing to stop', () async {
    await container.read(roomProvider.notifier).onCreateRoom();
    expect(_log.contains('stop audio'), isFalse);
    expect(container.read(roomProvider).currentRoom?.id, 'new-room');
  });
}
