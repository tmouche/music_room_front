import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/screens/room/provider.dart';

/// Who drives playback must follow the backend's `can_control`: the delegated
/// device when there is one, otherwise any device of the owner.
void main() {
  const owner = 'owner-id';
  const guest = 'guest-id';

  Room room({String? myConnection, String? delegate}) => Room(
        id: 'room',
        name: 'Room',
        owner: owner,
        myConnectionId: myConnection,
        delegateConnectionId: delegate,
      );

  group('without a delegate, control is ownership (as before)', () {
    for (final (user, expected) in [(owner, true), (guest, false), (null, false)]) {
      test('user $user -> $expected', () {
        final r = room(myConnection: 'my-device');
        final ownedBefore = r.owner == user;
        expect(r.isControlledBy(user), expected);
        expect(r.isControlledBy(user), ownedBefore);
      });
    }
  });

  group('with a delegate, only the delegated device controls', () {
    test('the delegated device, whoever its user', () {
      final r = room(myConnection: 'device-b', delegate: 'device-b');
      expect(r.isControlledBy(guest), isTrue);
    });

    test('the owner loses control', () {
      final r = room(myConnection: 'device-a', delegate: 'device-b');
      expect(r.isControlledBy(owner), isFalse);
    });

    test('another device of the delegated user does not control', () {
      final r = room(myConnection: 'device-c', delegate: 'device-b');
      expect(r.isControlledBy(guest), isFalse);
    });

    test('before Welcome (connection unknown) nothing controls', () {
      final r = room(delegate: 'device-b');
      expect(r.isControlledBy(owner), isFalse);
      expect(r.isControlledBy(guest), isFalse);
    });
  });

  test('revoking the delegate (copyWith null) gives control back to the owner', () {
    final r = room(myConnection: 'device-a', delegate: 'device-b')
        .copyWith(delegateConnectionId: null);
    expect(r.isControlledBy(owner), isTrue);
  });

  test('a copyWith that does not mention the delegate keeps it', () {
    final r = room(myConnection: 'device-a', delegate: 'device-b')
        .copyWith(name: 'Renamed');
    expect(r.delegateConnectionId, 'device-b');
  });

  test('RoomView.canControl is false outside of a room', () {
    expect(const RoomView(current: null, myId: owner).canControl, isFalse);
  });

  // The backend's check_edit_queue_access: `!is_licensed || has_license`.
  group('queue editing follows the license mode', () {
    Room licensed({required bool on, bool hasLicense = false}) => Room(
          id: 'room',
          name: 'Room',
          owner: owner,
          isLicensed: on,
          hasLicense: hasLicense,
        );

    test('license off: everyone may add (as before)', () {
      expect(licensed(on: false).canEditQueue(guest), isTrue);
      expect(licensed(on: false).canEditQueue(owner), isTrue);
    });

    test('license on: a guest without invitation may not', () {
      expect(licensed(on: true).canEditQueue(guest), isFalse);
    });

    test('license on: an invited guest may', () {
      expect(licensed(on: true, hasLicense: true).canEditQueue(guest), isTrue);
    });

    test('license on: the owner may, even before Welcome', () {
      expect(licensed(on: true).canEditQueue(owner), isTrue);
    });

    test('a RoomState without is_licensed keeps the current mode', () {
      final r = licensed(on: true).copyWith(isLicensed: null);
      expect(r.isLicensed, isTrue);
    });

    test('RoomView.canEditQueue is false outside of a room', () {
      expect(const RoomView(current: null, myId: owner).canEditQueue, isFalse);
    });
  });
}
