
import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_room/core/model/queue_item.dart';
import 'package:music_room/core/model/room.dart';
import 'package:music_room/core/model/room_user.dart';
import 'package:music_room/core/model/track.dart';
import 'package:music_room/core/notification/provider.dart';
import 'package:music_room/core/storage/session_storage.dart';
import 'package:music_room/core/utils/exception.dart';
import 'package:music_room/core/utils/logger.dart';
import 'package:music_room/features/auth/provider.dart';
import 'package:music_room/features/auth/state.dart';
import 'package:music_room/features/hifi/controller.dart';
import 'package:music_room/features/hifi/provider.dart';
import 'package:music_room/features/hifi/state.dart';
import 'package:music_room/features/room/impl_repository.dart';
import 'package:music_room/features/room/provider.dart';
import 'package:music_room/features/room/socket.dart';
import 'package:music_room/features/room/state.dart';

class RoomController extends Notifier<RoomState> with WidgetsBindingObserver {
  @override
  RoomState build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    return RoomState();
  }

  final RoomSocket  _socket = RoomSocket();
  StreamSubscription? _wsSubscription;
  ProviderSubscription? _processStateSubscription;
  static const Duration _wsEventTimeout = Duration(seconds: 15);
  static const List<Duration> _reconnectDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
  ];
  int   _roomGeneration = 0;
  int?  _reconnectingGeneration;

  RoomRepository get  _repo => ref.read(roomRepositoryProvider);
  HifiController get  _hifi => ref.read(hifiProvider.notifier);
  AuthState get       _auth => ref.read(authProvider);
  HifiState get       _hifiState => ref.read(hifiProvider);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshRoomsInBackground();
    }
  }

  Future<void> onRefreshRoom() async {
    final newAvailableRooms = await _repo.refreshRooms();
    state = state.copyWith(availableRooms: newAvailableRooms);
  }

  Future<void> onCreateRoom() async {
    final previousRoomId = state.currentRoom?.id;
    if (previousRoomId != null) await _leaveRoom(refreshRooms: false);
    final newRoom = await _repo.createRoom();
    state = state.copyWith(
      availableRooms: [
        ...state.availableRooms.where((room) => room.id != previousRoomId),
        newRoom,
      ],
    );
    await _joinRoom(newRoom);
    _refreshRoomsInBackground();
  }

  Future<void> onJoinRoom(Room room) async {
    if (state.currentRoom != null) await _leaveRoom();
    await _joinRoom(room);
  }

  Future<void> onLeaveRoom() async {
    if (state.currentRoom == null) return ;
    await _leaveRoom();
  }

   Future<void> onPrivatizeRoom() async {
    await _repo.privatizeRoom(state.currentRoom!.id);
    state = state.copyWith(currentRoom: state.currentRoom!.copyWith(isPublic: false));
    _refreshRoomsInBackground();
  }

  Future<void> onPublishRoom() async {
    await _repo.publishRoom(state.currentRoom!.id);
    state = state.copyWith(currentRoom: state.currentRoom!.copyWith(isPublic: true));
    _refreshRoomsInBackground();
  }

  Future<void> onDisableLicenseRoom() async {
    await _repo.disableLicenceRoom(state.currentRoom!.id);
    state = state.copyWith(currentRoom: state.currentRoom!.copyWith(isLicensed: false));
  }

  Future<void> onEnableLicenseRoom() async {
    await _repo.enableLicenceRoom(state.currentRoom!.id);
    state = state.copyWith(currentRoom: state.currentRoom!.copyWith(isLicensed: true));
  }

  Future<void> onDelegateRoom(RoomUser listener) async {
    final connectionId = listener.connectionId;
    if (connectionId == null) throw ApiException('This device cannot take control.');
    await _repo.delegateRoom(state.currentRoom!.id, listener.id, connectionId);
  }

  Future<void> onRevokeDelegateRoom() async {
    await _repo.revokeDelegateRoom(state.currentRoom!.id);
  }

  Future<void> onPlayNowTrack(Track track) async {
    final shouldSkip = state.currentRoom?.currentTrack != null;
    await _playNextTrack(track);
    if (shouldSkip) await _skipTrack();
  }

  Future<void> onPlayLastTrack(Track track) async {
    final room = state.currentRoom;
    if (room == null) return ;
    await _repo.addTrack(room.id, track.id);
  }

  Future<void> onPlayNextTrack(Track track) async {
    final room = state.currentRoom;
    if (room == null) return ;
    await _playNextTrack(track);
  }

  Future<void>  _playNextTrack(Track track) async {
    final roomId = state.currentRoom!.id;
    await _repo.addTrack(roomId, track.id);
    final queue = await _repo.getQueue(roomId);
    await _moveLastAddedToFront(roomId, queue, track.id);
  }

  Future<void>  _moveLastAddedToFront(String roomId, List<QueueItem> queue, int trackId) async {
    final added = queue.where((item) => item.trackId == trackId).lastOrNull;
    if (added == null || added.id == queue.first.id) return ;
    await _repo.reorderTrack(roomId, added.id, queue.first.position - 1);
  }

  Future<void> onRemoveTrack(QueueItem item) async {
    final room = state.currentRoom;
    if (room == null) return;
    final previousQueue = room.queue;
    _setQueue(room.id, previousQueue.where((queued) => queued.id != item.id).toList());
    try {
      await _repo.removeTrack(room.id, item.id);
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        await _reloadQueue(room.id);
      } else {
        _setQueue(room.id, previousQueue);
      }
      rethrow;
    } catch (_) {
      _setQueue(room.id, previousQueue);
      rethrow;
    }
  }

  Future<void> onReorderTrack(int oldIndex, int newIndex,) async {
    await _reorderTrack(oldIndex, newIndex);
  }

  Future<List<Track>>  onSearchTrack(String query) async {
    final rawTracks = await _repo.searchTrack(query);
    final items = rawTracks['data']?['items'] as List<dynamic>? ?? [];
    return items.map((j) => Track.fromJson(j)).toList();
  }

  Future<void> onResumeTrack() async {
    await _resumeTrack();
  }

  Future<void> onPauseTrack() async {
    await _pauseTrack();
  }


  Future<void> onSkipTrack() async {
    await _skipTrack();
  }

  Future<void> onRestartTrack() async {
    await _hifi.seekTrack(Duration.zero);
    _socket.sendSeek(Duration.zero);
  }

  Future<void> _connectToRoom(String roomId) async {
    await _disconnectFromRoom(roomId);
    final token = await SessionStorage.getAccessToken();
    if (token == null) return ;
    await _socket.connect(roomId, token);
    _wsSubscription = _socket.events
      .asyncMap(_wsEvent)
      .listen((_) {}, onError: (Object e) => logger.error('WS event error', error: e));
    await _repo.joinRoom(roomId);
    _hifi.openSubscription();
    _processStateSubscription = ref.listen(hifiProvider.select((s) => s.processState), (_, processingState) async {
      final bool  canControl = state.currentRoom?.isControlledBy(_auth.user?.id) ?? false;
      if (processingState == ProcessingState.completed && canControl) {
        await _skipTrack();
      }
    });
  }

  Future<void> _disconnectFromRoom(String roomId) async {
    await _closeSubscription();
    await _socket.disconnect();
    await _repo.leaveRoom(roomId);
  }

  Future<void>  _wsEvent(RoomEvent event) async {
    try {
      await switch (event) {
        RoomStateEvent e => _roomStateWsEvent(e),
        UserStateEvent e => _userStateWsEvent(e),
        WelcomeEvent e => _welcomeWsEvent(e),
        RoomClosedEvent _ => _closeRoomWsEvent(),
        RoomDisconnectedEvent _ => _disconnectedWsEvent(),
      }.timeout(_wsEventTimeout);
    } catch (e){
      await _stopTrack();
      rethrow ;
    }
  }

  Future<void>  _roomStateWsEvent(RoomStateEvent event) async {
    final bool  hasTrackChanged = (
      state.currentRoom!.currentTrack != event.currentTrack 
      && state.currentRoom!.currentTrack?.id != event.currentTrack?.id
    );
    final bool  canControl = state.currentRoom?.isControlledBy(_auth.user?.id) ?? false;
    _roomStateWsEventQueueUpdate(event);
    if (hasTrackChanged) {
      await _roomStateWsEventUpdateTrack(event);
    } else if (
      state.currentRoom!.currentTrack == null
      && state.currentRoom!.queue.isNotEmpty
      && canControl
    ) {
      await _roomStateWsEventStartTrack();
    } else if (
        state.currentRoom?.currentTrack != null
      && state.currentRoom?.currentTrack?.id == event.currentTrack?.id
    ) {
      await _roomStateWsEventUpdatePosition(event);
    } else {
    }
  }

  Future<void>  _userStateWsEvent(UserStateEvent event) async {
    final newRoom = state.currentRoom!.copyWith(
      owner: event.ownerId ?? state.currentRoom!.owner,
      listeners: event.listeners,
      delegateConnectionId: event.delegateConnectionId,
    );
    state = state.copyWith(currentRoom: newRoom);
  }

  Future<void>  _welcomeWsEvent(WelcomeEvent event) async {
    final room = state.currentRoom;
    if (room == null) {
      logger.warning('Welcome received outside of a room');
      return;
    }
    state = state.copyWith(
      currentRoom: room.copyWith(
        myConnectionId: event.connectionId,
        hasLicense: event.hasLicense,
      ),
    );
  }

  Future<void>  _closeRoomWsEvent() async {
    state = state.copyWith(roomClosedMessage: 'Room closed by owner');
    await _leaveRoom();
  }

  Future<void>  _disconnectedWsEvent() async {
    final room = state.currentRoom;
    if (room == null || _reconnectingGeneration == _roomGeneration) return;
    unawaited(_reconnect(room.id));
  }

  Future<void>  _reconnect(String roomId) async {
    final generation = _roomGeneration;
    bool stillHere() => _roomGeneration == generation;
    _reconnectingGeneration = generation;
    final notification = ref.read(notificationProvider.notifier);
    notification.hint('Reconnecting…', description: 'Connection to the room lost');
    try {
      for (final delay in _reconnectDelays) {
        await Future.delayed(delay);
        if (!stillHere()) return;
        try {
          await _repo.getRoom(roomId);
        } on ApiException catch (e) {
          if (e.statusCode == 403 || e.statusCode == 404) {
            if (stillHere()) await _leaveAfterDisconnection(e.message);
            return;
          }
          continue;
        } catch (_) {
          continue;
        }
        final token = await SessionStorage.getAccessToken();
        if (!stillHere() || token == null) return;
        try {
          await _socket.connect(roomId, token);
        } catch (e) {
          logger.debug('Reconnection attempt failed: $e');
          continue;
        }
        if (!stillHere()) {
          await _socket.disconnect();
          return;
        }
        notification.success('Reconnected');
        return;
      }
      if (stillHere()) await _leaveAfterDisconnection('Connection to the room lost');
    } finally {
      if (_reconnectingGeneration == generation) _reconnectingGeneration = null;
    }
  }

  Future<void>  _leaveAfterDisconnection(String message) async {
    state = state.copyWith(roomClosedMessage: message);
    await _leaveRoom();
  }

  void  _roomStateWsEventQueueUpdate(RoomStateEvent event) {
    final newRoom = state.currentRoom!.copyWith(
      queue: event.queue,
      currentItemId: event.currentItemId,
      isLicensed: event.isLicensed,
    );
    state = state.copyWith(currentRoom: newRoom);
  }

  Future<void>  _roomStateWsEventUpdateTrack(RoomStateEvent event) async {
    final newRoom = state.currentRoom!.copyWith(
      currentTrack: event.currentTrack,
      status: 1,
      positionAtLastSync: Duration.zero,
      updatedAt: DateTime.now(),
    );
    final position = _eventLivePosition(event) ?? Duration.zero;
    state = state.copyWith(currentRoom: newRoom);
    if (event.currentTrack == null) {
      await _stopTrack();
    } else {
      await _playTrack(event.currentTrack!, position: position, play: event.isPlaying);
      await _roomStateWsEventUpdatePosition(event);
    }
  } 

  Future<void>  _roomStateWsEventStartTrack() async {
    await _skipTrack();
  }

  Future<void>  _roomStateWsEventUpdatePosition(RoomStateEvent event) async {
    if (_hifiState.isPlaying != event.isPlaying) {
      event.isPlaying ? _hifi.resumeTrack() : _hifi.pauseTrack();
    }
    final Duration? position = _eventLivePosition(event);
    if (position != null && _haveToChangePosition(position)) {
      await _hifi.seekTrack(position);
    }
  }

  Duration? _eventLivePosition(RoomStateEvent event) {
    if (event.position == null) return null;
    if (!event.isPlaying) return event.position;
    return _socket.clock.livePosition(event.position!, event.timestamp);
  }

  Future<void>  _playTrack(Track newTrack, {Duration position = Duration.zero, bool play = true}) async {
    final streamUrl = await _repo.getStreamUrl(newTrack.id);
    final enrichedTrack = newTrack.copyWith(streamUrl: streamUrl);
    await _hifi.stopTrack();
    await _hifi.setTrack(enrichedTrack, position);
    if (play) _hifi.resumeTrack();
    final newRoom = state.currentRoom?.copyWith(currentTrack: enrichedTrack);
    state = state.copyWith(currentRoom: newRoom);
  }

  Future<void>  _resumeTrack() async {
    _hifi.resumeTrack();
    _socket.sendPlay(_hifiState.position);
  }

  Future<void>  _pauseTrack() async {
    _hifi.pauseTrack();
    _socket.sendPause(_hifiState.position);
  }

  Future<void> _stopTrack() async {
    final newRoom = state.currentRoom?.copyWith(currentTrack: null);
    state = state.copyWith(currentRoom: newRoom);
    await  _hifi.stopTrack();
  }

  Future<void> _joinRoom(Room room) async {
    _roomGeneration++;
    await _repo.getRoom(room.id);
    await _connectToRoom(room.id);
    state = state.copyWith(
      currentRoom: room,
    );
  }

  Future<void>  _leaveRoom({bool refreshRooms = true}) async {
    _roomGeneration++;
    try {
      await _stopTrack();
      await _disconnectFromRoom(state.currentRoom!.id);
    } finally {
      state = state.copyWith(currentRoom: null);
      if (refreshRooms) _refreshRoomsInBackground();
    }
  }

  Future<void>  _skipTrack() async {
    final itemId = state.currentRoom?.currentItemId;
    await _stopTrack();
    _socket.sendNext(itemId);
  }

  Future<void> _reorderTrack(int oldIndex, int newIndex) async {
    if (oldIndex == newIndex) return ;
    final String          roomId = state.currentRoom!.id;
    final List<QueueItem> previousQueue = state.currentRoom!.queue;
    final List<QueueItem> newQueue = List.of(previousQueue);
    final QueueItem       item = newQueue.removeAt(oldIndex);
    newQueue.insert(newIndex, item);
    final double          newPosition = _positionBetweenNeighbours(newQueue, newIndex);
    newQueue[newIndex] = QueueItem(
      id: item.id,
      roomId: item.roomId,
      trackId: item.trackId,
      position: newPosition,
      track: item.track,
    );
    _setQueue(roomId, newQueue);
    try {
      await _repo.reorderTrack(roomId, item.id, newPosition);
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        await _reloadQueue(roomId);
        throw ApiException('The queue changed meanwhile, try again.', 409);
      }
      _setQueue(roomId, previousQueue);
      rethrow;
    } catch (_) {
      _setQueue(roomId, previousQueue);
      rethrow;
    }
  }

  void _setQueue(String roomId, List<QueueItem> queue) {
    if (state.currentRoom?.id != roomId) return;
    state = state.copyWith(currentRoom: state.currentRoom!.copyWith(queue: queue));
  }

  Future<void> _reloadQueue(String roomId) async {
    _setQueue(roomId, await _repo.getQueue(roomId));
  }

  double  _positionBetweenNeighbours(List<QueueItem> queue, int index) {
    final bool hasPrevious = index > 0;
    final bool hasNext = index < queue.length - 1;
    if (hasPrevious && hasNext) {
      return (queue[index - 1].position + queue[index + 1].position) / 2;
    }
    if (hasPrevious) return queue[index - 1].position + 1;
    if (hasNext) return queue[index + 1].position - 1;
    return queue[index].position;
  }

  void _refreshRoomsInBackground() {
    unawaited(onRefreshRoom().catchError((Object _) {}));
  }

  void clearRoomClosedMessage() {
    state = state.copyWith(roomClosedMessage: null);
  }

  bool  _haveToChangePosition(Duration position) {
      if ((
        _hifiState.position.inMilliseconds - position.inMilliseconds
      ).abs() > 1000) {
        return true;
      }
      return false;
  }

  Future<void> _closeSubscription() async {
    await _wsSubscription?.cancel();
    _wsSubscription = null;
    _processStateSubscription?.close();
    _processStateSubscription = null;
    _hifi.closeSubscription();
  }
}
