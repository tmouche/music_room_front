import 'package:flutter_test/flutter_test.dart';
import 'package:music_room/core/utils/extention.dart';

void main() {
  final cases = {
    Duration.zero: '0:00',
    const Duration(seconds: 29): '0:29',
    const Duration(seconds: 30): '0:30',
    const Duration(milliseconds: 59600): '0:59',
    const Duration(seconds: 60): '1:00',
    const Duration(seconds: 89): '1:29',
    const Duration(seconds: 150): '2:30',
    const Duration(minutes: 3, seconds: 41): '3:41',
    const Duration(hours: 1, minutes: 1, seconds: 5): '61:05',
  };

  cases.forEach((duration, expected) {
    test('${duration.inMilliseconds} ms -> $expected', () {
      expect(duration.toTrackTime(), expected);
    });
  });
}
