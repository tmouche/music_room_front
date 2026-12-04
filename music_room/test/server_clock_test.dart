import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/features/room/server_clock.dart';

void main() {
  final serverNow = DateTime.utc(2026, 12, 4, 18, 0, 0);
  const latency = Duration(milliseconds: 40);

  /// A device whose clock is off by [skew] from the server's.
  (ServerClock, DateTime Function()) device(Duration skew) {
    var local = serverNow.add(skew);
    final clock = ServerClock(localNow: () => local);
    // A message sent at serverNow arrives [latency] later on the device.
    clock.addSample(serverNow, local.add(latency));
    local = local.add(latency);
    return (clock, () => local);
  }

  // The room state: 10 s into the track at serverNow, still playing.
  const position = Duration(seconds: 10);

  test('a correct clock: same result as the device clock (as before)', () {
    final (clock, _) = device(Duration.zero);
    final before = position + serverNow.add(latency).difference(serverNow);
    final now = clock.livePosition(position, serverNow);
    expect((now - before).inMilliseconds.abs(), lessThan(50));
  });

  for (final skew in [const Duration(seconds: 5), const Duration(seconds: -5), const Duration(minutes: 1)]) {
    test('a device clock off by ${skew.inSeconds} s is corrected', () {
      final (clock, _) = device(skew);
      final live = clock.livePosition(position, serverNow);
      // Truth: 10 s + the 40 ms the message took. Within the latency.
      expect((live - (position + latency)).inMilliseconds.abs(), lessThanOrEqualTo(latency.inMilliseconds));
    });
  }

  test('the device clock alone would be off by the whole skew', () {
    const skew = Duration(seconds: 5);
    final local = serverNow.add(skew).add(latency);
    final naive = position + local.difference(serverNow);
    expect(naive - (position + latency), skew);
  });

  test('the least delayed sample wins', () {
    final clock = ServerClock(localNow: () => serverNow);
    clock.addSample(serverNow, serverNow.add(const Duration(milliseconds: 300)));
    clock.addSample(serverNow, serverNow.add(const Duration(milliseconds: 20)));
    clock.addSample(serverNow, serverNow.add(const Duration(milliseconds: 150)));
    expect(clock.offset, const Duration(milliseconds: -20));
  });

  test('only the last 10 samples count, so a corrected clock is followed', () {
    final clock = ServerClock(localNow: () => serverNow);
    clock.addSample(serverNow, serverNow.subtract(const Duration(seconds: 30)));
    for (var i = 0; i < 10; i++) {
      clock.addSample(serverNow, serverNow);
    }
    expect(clock.offset, Duration.zero);
  });

  test('reset forgets the samples (new connection)', () {
    final clock = ServerClock(localNow: () => serverNow);
    clock.addSample(serverNow, serverNow.subtract(const Duration(seconds: 5)));
    clock.reset();
    expect(clock.offset, Duration.zero);
  });
}
