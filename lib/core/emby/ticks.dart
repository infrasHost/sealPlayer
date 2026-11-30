/// Emby expresses all time positions in "ticks": 1 second = 10,000,000 ticks
/// (i.e. units of 100 nanoseconds). This holds true for PositionTicks,
/// RunTimeTicks, StartPositionTicks, etc.
library;

/// Ticks per second (100-nanosecond units).
const int ticksPerSecond = 10000000;

/// Convert seconds (as reported by mpv `time-pos`) to Emby ticks.
int secondsToTicks(num seconds) => (seconds * ticksPerSecond).round();

/// Convert Emby ticks to seconds.
double ticksToSeconds(int ticks) => ticks / ticksPerSecond;

/// Convert ticks to a [Duration].
Duration ticksToDuration(int ticks) =>
    Duration(microseconds: (ticks / 10).round());

/// Convert a [Duration] to ticks.
int durationToTicks(Duration d) => d.inMicroseconds * 10;
