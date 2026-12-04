import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/model/friend.dart';
import 'package:music_room/core/model/invitation.dart';

/// Shapes of GET /friends and GET /me/invitations of the local backend: the
/// names come with each entry, no GET /users/{id} needed.
void main() {
  const me = 'user-b';

  group('Friend.fromJson', () {
    final fromBackend = {
      'user_id_1': 'user-a', 'user_id_2': me, 'sender_id': 'user-a',
      'is_pending': true, 'friend_id': 'user-a', 'username': 'frA',
    };

    test('takes the username and friend id the backend sends', () {
      final friend = Friend.fromJson(fromBackend, me);
      expect(friend.username, 'frA');
      expect(friend.friendId, 'user-a');
      expect(friend.isPending, isTrue);
      expect(friend.isSender, isFalse);
    });

    test('without friend_id (mock data), works it out from the pair', () {
      final friend = Friend.fromJson({...fromBackend}..remove('friend_id'), me);
      expect(friend.friendId, 'user-a');
    });
  });

  group('Invitation.fromJson', () {
    final fromBackend = {
      'id': 'inv-1', 'room_id': 'room-1', 'inviter_id': 'user-a',
      'invitee_id': me, 'is_pending': true, 'created_at': '2026-12-04T17:40:00Z',
      'inviter_username': 'frA', 'room_name': "frA's room",
    };

    test("takes the inviter's username and the room's name", () {
      final invitation = Invitation.fromJson(fromBackend);
      expect(invitation.inviterUsername, 'frA');
      expect(invitation.roomName, "frA's room");
    });

    test('older data without them still parses', () {
      final invitation = Invitation.fromJson({...fromBackend}
        ..remove('inviter_username')
        ..remove('room_name'));
      expect(invitation.inviterUsername, isNull);
      expect(invitation.roomName, isNull);
    });
  });
}
