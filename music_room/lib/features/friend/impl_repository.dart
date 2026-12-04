
import 'package:music_room/core/model/friend.dart';
import 'package:music_room/core/network/api_client.dart';
import 'package:music_room/core/network/api_path.dart';

class FriendRepository {
  FriendRepository();

  Future<List<Friend>>  getFriends(String myId) async {
    // Each entry already carries the friend's id and username.
    final response = await ApiClient.get(ApiPath.friends);
    return List<dynamic>.from(response)
      .map((item) => Friend.fromJson(item, myId))
      .toList();
  }

  Future<void>  addFriend(String username) async {
    await ApiClient.post(ApiPath.friends, body: {'username': username});
  }

  Future<void>  deleteFriend(String userId) async {
    await ApiClient.delete(ApiPath.friendsDelete(userId));
  }

  Future<void>  inviteToRoom(String roomId, String inviteeId) async {
    await ApiClient.post(ApiPath.roomsInvite(roomId, inviteeId));
  }

  Future<void>  acceptFriendInvite(String userId) async {
    await ApiClient.post(ApiPath.friendsInviteAccept(userId));
  }

  Future<void>  rejectFriendInvite(String userId) async {
    await ApiClient.delete(ApiPath.friendsInviteReject(userId));
  }

}