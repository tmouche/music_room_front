import 'package:music_room/core/model/queue_item.dart';
import 'package:music_room/core/model/room_user.dart';
import 'package:music_room/core/model/track.dart';

class Room {
  Room({
    required this._id,
    required this._name,
    required this._owner,
    this._isPublic = true,
    this._isLicensed = false,
    this._listeners = const [],
    this._positionAtLastSync = Duration.zero,
    this._queue = const [],
    this._status = 0,
    this._currentTrack,
    this._currentItemId,
    this._myConnectionId,
    this._delegateConnectionId,
    this._hasLicense = false,
    DateTime? updatedAt,
  }) : _updatedAt = updatedAt ?? DateTime.now().toUtc();

  final String          _id;
  final String          _name;
  final String          _owner;
  final bool            _isPublic;
  final bool            _isLicensed;
  final List<RoomUser>  _listeners;
  final Duration        _positionAtLastSync;
  final List<QueueItem> _queue;
  final int             _status;
  final Track?          _currentTrack;
  /// Queue entry [currentTrack] came from, sent back with `NextTrack`.
  final String?         _currentItemId;
  /// This device's connection, from `Welcome`.
  final String?         _myConnectionId;
  /// The device playback is delegated to, `null` when the owner controls it.
  final String?         _delegateConnectionId;
  /// Whether this user may edit the queue while [isLicensed] is on (owner, or
  /// accepted invitation), from `Welcome`.
  final bool            _hasLicense;
  final DateTime?       _updatedAt;

  String get id => _id;
  String get name => _name;
  Track? get currentTrack => _currentTrack;
  String? get currentItemId => _currentItemId;
  String? get myConnectionId => _myConnectionId;
  String? get delegateConnectionId => _delegateConnectionId;
  bool get hasLicense => _hasLicense;
  String get owner => _owner;
  List<QueueItem> get queue => _queue;
  List<RoomUser> get listeners => _listeners;
  bool get isPublic => _isPublic;
  bool get isLicensed => _isLicensed;

  /// People, not devices: the server lists a user once per connected device.
  int get people => _listeners.map((listener) => listener.id).toSet().length;

  /// The devices of each user, in the order the server lists them.
  List<List<RoomUser>> get listenersByUser {
    final byUser = <String, List<RoomUser>>{};
    for (final device in _listeners) {
      byUser.putIfAbsent(device.id, () => []).add(device);
    }
    return byUser.values.toList();
  }

  /// Whether the device of [userId] drives playback, the backend's rule: the
  /// delegated device when there is one, otherwise any device of the owner.
  bool isControlledBy(String? userId) {
    final delegate = _delegateConnectionId;
    if (delegate != null) return delegate == _myConnectionId;
    return _owner == userId;
  }

  /// Whether [userId] may add to, reorder or remove from the queue, the
  /// backend's rule: anyone without the license mode, otherwise the owner or
  /// an invited user.
  bool canEditQueue(String? userId) =>
      !_isLicensed || _owner == userId || _hasLicense;

  factory Room.fromJson(Map<String, dynamic> json) {
    return Room(
      id: json['id'],
      name: json['name'] ?? 'Unnamed Room',
      owner: json['owner_id'],
      isPublic: json['is_public'] ?? true,
      isLicensed: json['has_license'] ?? json['is_licensed'] ?? false,
      status: (json['is_playing'] == true) ? 1 : 0,
      positionAtLastSync: Duration(
        milliseconds: (json['current_position']?.toDouble() ?? 0.0).toInt(),
      ),
    );
  }

  static const _unset = Object();

  Room copyWith({
    String? id,
    String? name,
    String? owner,
    bool? isPublic,
    bool? isLicensed,
    List<RoomUser>? listeners,
    Duration? positionAtLastSync,
    List<QueueItem>? queue,
    int? status,
    Object? currentTrack = _unset,
    Object? currentItemId = _unset,
    Object? myConnectionId = _unset,
    Object? delegateConnectionId = _unset,
    bool? hasLicense,
    DateTime? updatedAt,
  }) {
    return Room(
      id: id ?? _id,
      name: name ?? _name,
      owner: owner ?? _owner,
      isPublic: isPublic ?? _isPublic,
      isLicensed: isLicensed ?? _isLicensed,
      listeners: listeners ?? _listeners,
      positionAtLastSync: positionAtLastSync ?? _positionAtLastSync,
      queue: queue ?? _queue,
      status: status ?? _status,
      currentTrack:  identical(currentTrack, _unset) ? _currentTrack : currentTrack as Track?,
      currentItemId: identical(currentItemId, _unset) ? _currentItemId : currentItemId as String?,
      myConnectionId: identical(myConnectionId, _unset) ? _myConnectionId : myConnectionId as String?,
      delegateConnectionId: identical(delegateConnectionId, _unset) ? _delegateConnectionId : delegateConnectionId as String?,
      hasLicense: hasLicense ?? _hasLicense,
      updatedAt: updatedAt ?? _updatedAt,
    );
  }

  Duration get currentPosition {
    if (_currentTrack == null) return Duration.zero;
    if (_status != 1) return _positionAtLastSync;

    final now = DateTime.now();
    final elapsed = now.difference(_updatedAt!);
    final calculatedPos = _positionAtLastSync + elapsed;

    if (calculatedPos > _currentTrack.duration) {
      return _currentTrack.duration;
    }
    return calculatedPos;
  }

}
