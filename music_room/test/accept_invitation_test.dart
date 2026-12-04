import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/model/invitation.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/features/inbox/impl_repository.dart';
import 'package:music_room/features/inbox/provider.dart';
import 'package:music_room/features/inbox/state.dart';
import 'package:music_room/features/room/controller.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';

class _FakeInboxRepository extends InboxRepository {
  final accepted = <String>[];

  @override
  Future<void> acceptInvitation(String invitationId) async => accepted.add(invitationId);
}

class _FakeRoomRepository extends RoomRepository {
  bool roomGone = false;

  @override
  Future<Room> getRoom(String roomId) async {
    if (roomGone) throw ApiException('Room not found', 404);
    return Room(id: roomId, name: 'Invited room', owner: 'owner');
  }
}

/// Records the joins instead of opening a WebSocket.
class _RecordingRoomController extends RoomController {
  final joined = <String>[];

  @override
  Future<void> onRefreshRoom() async {}

  @override
  Future<void> onJoinRoom(Room room) async => joined.add(room.id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeInboxRepository inbox;
  late _FakeRoomRepository rooms;
  late _RecordingRoomController roomController;
  late ProviderContainer container;

  final invitation = Invitation(id: 'inv-1', roomId: 'room-1', inviterId: 'owner', roomName: "owner's room");

  setUp(() {
    inbox = _FakeInboxRepository();
    rooms = _FakeRoomRepository();
    roomController = _RecordingRoomController();
    container = ProviderContainer(overrides: [
      inboxRepositoryProvider.overrideWithValue(inbox),
      roomRepositoryProvider.overrideWithValue(rooms),
      roomProvider.overrideWith(() => roomController),
    ]);
    container.read(inboxProvider.notifier).state = InboxState(invitations: [invitation]);
  });

  tearDown(() => container.dispose());

  test('accepting joins the invited room', () async {
    await container.read(inboxProvider.notifier).acceptInvitation(invitation);
    expect(inbox.accepted, ['inv-1']);
    expect(roomController.joined, ['room-1']);
    expect(container.read(inboxProvider).invitations, isEmpty);
  });

  test('a room gone meanwhile: the error reaches the caller, nothing is joined', () async {
    rooms.roomGone = true;
    await expectLater(
      container.read(inboxProvider.notifier).acceptInvitation(invitation),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Room not found')),
    );
    expect(roomController.joined, isEmpty);
  });
}
