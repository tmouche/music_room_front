import 'package:music_room/core/model/invitation.dart';
import 'package:music_room/core/network/api_client.dart';
import 'package:music_room/core/network/api_path.dart';

class InboxRepository {
  InboxRepository();

  Future<List<Invitation>>  getInvitations() async {
    final response = await ApiClient.get(ApiPath.invitations);
    return List<dynamic>.from(response)
      .map((json) => Invitation.fromJson(json))
      .toList();
  }

  Future<void>  acceptInvitation(String invitationId) async {
    await ApiClient.post(ApiPath.invitationsAccept(invitationId));
  }

  Future<void>  rejectInvitation(String invitationId) async {
    await ApiClient.post(ApiPath.invitationsReject(invitationId));
  }
}
