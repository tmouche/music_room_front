class RoomUser {
  final String id;
  final String username;
  /// The device this entry is: a user connected twice is listed twice.
  final String? connectionId;
  final String? deviceName;

  RoomUser({
    required this.id,
    required this.username,
    this.connectionId,
    this.deviceName,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoomUser && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
