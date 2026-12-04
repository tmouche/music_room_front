class ServerClock {
  ServerClock({DateTime Function()? localNow})
    : _localNow = localNow ?? (() => DateTime.now().toUtc());

  static const int _maxSamples = 10;

  final DateTime Function() _localNow;
  final List<Duration> _samples = [];

  Duration get offset => _samples.isEmpty
      ? Duration.zero
      : _samples.reduce((best, sample) => sample > best ? sample : best);

  void addSample(DateTime serverTime, DateTime receivedAt) {
    _samples.add(serverTime.toUtc().difference(receivedAt.toUtc()));
    if (_samples.length > _maxSamples) _samples.removeAt(0);
  }

  DateTime now() => _localNow().add(offset);

  Duration livePosition(Duration position, DateTime validAt) =>
      position + now().difference(validAt.toUtc());

  void reset() => _samples.clear();
}
