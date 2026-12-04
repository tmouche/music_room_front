/// The server's clock, as seen from this device.
///
/// Room states give positions at instants of the server's clock: reading them
/// with the device's clock puts playback off by however far that clock is off.
/// Every server message carries `server_time`; compared with the device's time
/// when it arrives, it gives the offset between the two clocks.
class ServerClock {
  ServerClock({DateTime Function()? localNow})
    : _localNow = localNow ?? (() => DateTime.now().toUtc());

  /// Recent samples only, so that a device clock corrected meanwhile is
  /// followed.
  static const int _maxSamples = 10;

  final DateTime Function() _localNow;
  final List<Duration> _samples = [];

  /// Server time minus device time. Network delay only ever makes a sample
  /// smaller than the real offset, so the largest recent one is the best.
  Duration get offset => _samples.isEmpty
      ? Duration.zero
      : _samples.reduce((best, sample) => sample > best ? sample : best);

  /// [serverTime] is the server's time when it sent a message, [receivedAt]
  /// the device's time when the message arrived.
  void addSample(DateTime serverTime, DateTime receivedAt) {
    _samples.add(serverTime.toUtc().difference(receivedAt.toUtc()));
    if (_samples.length > _maxSamples) _samples.removeAt(0);
  }

  /// The server's time now.
  DateTime now() => _localNow().add(offset);

  /// Where playback is now, given that it was at [position] at [validAt] (a
  /// server time) and has been playing since.
  Duration livePosition(Duration position, DateTime validAt) =>
      position + now().difference(validAt.toUtc());

  /// Forgets the samples, e.g. on a new connection.
  void reset() => _samples.clear();
}
