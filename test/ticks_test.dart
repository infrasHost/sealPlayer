import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/ticks.dart';

void main() {
  group('ticks conversion', () {
    test('1 second == 10,000,000 ticks', () {
      expect(secondsToTicks(1), 10000000);
      expect(ticksPerSecond, 10000000);
    });

    test('fractional seconds round to nearest tick', () {
      expect(secondsToTicks(1.5), 15000000);
      expect(secondsToTicks(0.0000001), 1);
    });

    test('ticksToSeconds is the inverse', () {
      expect(ticksToSeconds(10000000), 1.0);
      expect(ticksToSeconds(15000000), 1.5);
    });

    test('duration round-trips', () {
      const d = Duration(minutes: 2, seconds: 3, milliseconds: 500);
      final ticks = durationToTicks(d);
      expect(ticks, d.inMicroseconds * 10);
      expect(ticksToDuration(ticks), d);
    });

    test('typical movie runtime stays well under 2^53', () {
      // 3 hours in ticks — must be exactly representable as a Dart int/double.
      final ticks = secondsToTicks(3 * 3600);
      expect(ticks, 108000000000);
      expect(ticks < 9007199254740992, isTrue); // 2^53
    });
  });
}
