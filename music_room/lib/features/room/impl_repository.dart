import 'dart:async';
import 'package:music_room/core/model/queue_item.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/network/api_client.dart';
import 'package:music_room/core/network/api_path.dart';
import 'package:music_room/core/utils/exception.dart';

class RoomRepository {
  RoomRepository();
  
  Future<List<Room>> getRooms() async {
    final response = await ApiClient.get(ApiPath.rooms);
    if (response is List) {
      return response.map((data) => Room.fromJson(data)).toList();
    }
    return [];
  }

  Future<List<Room>> refreshRooms() async {
    return await getRooms();
  }

  /// Fails with the backend's reason (room closed, not invited...) when the
  /// caller may not open the room: the WebSocket upgrade cannot carry it.
  Future<Room> getRoom(String roomId) async {
    final response = await ApiClient.get(ApiPath.roomsGet(roomId));
    return Room.fromJson(response);
  }

  Future<Room> createRoom() async {
    final response = await ApiClient.post(ApiPath.rooms);
    return Room.fromJson(response);
  }

  Future<void> joinRoom(String roomId) async {}

  Future<void> leaveRoom(String roomId) async {}

  Future<void> privatizeRoom(String roomId) async {
    await ApiClient.post(ApiPath.roomsPrivatize(roomId));
  }

  Future<void> publishRoom(String roomId) async {
    await ApiClient.post(ApiPath.roomsPublish(roomId));
  }

  Future<void> disableLicenceRoom(String roomId) async {
    await ApiClient.post(ApiPath.roomsLicenceDisable(roomId));
  }

  Future<void> enableLicenceRoom(String roomId) async {
    await ApiClient.post(ApiPath.roomsLicenceEnable(roomId));
  }

  /// Hands playback control to one device ([connectionId]) of [userId].
  Future<void> delegateRoom(String roomId, String userId, String connectionId) async {
    await ApiClient.post(
      ApiPath.roomsDelegate(roomId),
      body: {'user_id': userId, 'connection_id': connectionId}
    );
  }

  /// Gives playback control back to the owner.
  Future<void> revokeDelegateRoom(String roomId) async {
    await ApiClient.delete(ApiPath.roomsDelegate(roomId));
  }

  Future<List<QueueItem>> getQueue(String roomId) async {
    final response = await ApiClient.get(ApiPath.roomsTrackManage(roomId));
    return List<dynamic>.from(response)
      .map((json) => QueueItem.fromJson(json))
      .toList();
  }

  Future<void> addTrack(String roomId, int trackId) async {
    await ApiClient.post(
      ApiPath.roomsTrackManage(roomId),
      body: {'track_id': trackId}
    );
  }

  /// [itemId] is the queue item's id, not the track's.
  Future<void> removeTrack(String roomId, String itemId) async {
    await ApiClient.delete(
      ApiPath.roomsTrackManage(roomId),
      body: {'id': itemId}
    );
  }

  Future <void> reorderTrack(
    String roomId,
    String itemId,
    double newPosition,
  ) async {
    await ApiClient.patch(
      ApiPath.roomsTrackManage(roomId),
      body: {'id': itemId, 'new_position': newPosition}
    );
  }

  Future<Map<String, dynamic>> searchTrack(
    String query
  ) async {
    final encodedQuery = Uri.encodeComponent(query);
    final response = await ApiClient.get(ApiPath.hifiSearchTrack(encodedQuery));
    return response;
  }

  Future<String> getStreamUrl(int trackId) async {
    final response = await ApiClient.get(ApiPath.hifiTrackStream(trackId.toString()));
    final streamUrl = response['stream_url'] as String?;
    if (streamUrl == null || streamUrl.isEmpty) {
      throw StreamException('No stream Url found to track n*$trackId');
    }
    return _resolveStreamUrl(streamUrl);
  }

  /// The backend answers with either the provider's URL or, for streams it
  /// has to relay (HLS in a browser), a path on its own API.
  static String _resolveStreamUrl(String streamUrl) {
    final uri = Uri.parse(streamUrl);
    if (uri.hasScheme) return streamUrl;

    final base = Uri.parse(ApiClient.baseUrl);
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base
        .replace(path: '$basePath${uri.path}', query: uri.query)
        .toString();
  }
}