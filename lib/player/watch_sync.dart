import 'dart:math';

import '../core/storage/pref.dart';

enum SyncMode {
  smooth,
  jump,
  playPause;

  static SyncMode parse(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull ?? smooth;
}

final prefSyncMode = Pref<String>('beacon.syncMode', SyncMode.smooth.name);
final prefSyncTolerance = Pref<int>('beacon.tolerance', 5);

/// One follower's correction state. Cooldowns use elapsed local milliseconds,
/// independent of clock adjustments from the server.
class WatchSync {
  WatchSync(this.normalSpeed);

  double normalSpeed;
  SyncMode mode = SyncMode.smooth;
  int tolerance = 5;
  double _factor = 1;
  int _resumeAt = 0;

  void configure(Object? method, Object? seconds) {
    mode = SyncMode.parse(method);
    tolerance = seconds is int
        ? seconds.clamp(1, 15)
        : prefSyncTolerance.fallback;
    _factor = 1;
  }

  void suspend() => _factor = 1;

  void manualSeek(int now) {
    _resumeAt = max(_resumeAt, now + 3000);
    suspend();
  }

  ({bool seek, double speed}) follow({
    required int now,
    required double difference,
    bool paused = false,
    bool explicitSeek = false,
  }) {
    final gap = difference.abs();
    final limit = max(tolerance * 3, 15);
    final outside = gap > tolerance;
    if (mode == SyncMode.playPause || now < _resumeAt) {
      suspend();
    } else if (outside &&
        (mode == SyncMode.jump || gap > limit || explicitSeek)) {
      _resumeAt = now + 4000;
      suspend();
      return (seek: true, speed: normalSpeed);
    } else if (paused ||
        gap <= tolerance * .4 ||
        !outside && (_factor - 1) * difference < 0) {
      suspend();
    } else if (outside) {
      // Adjust in small steps, then hold the last rate inside the outer
      // threshold until playback is safely back in sync.
      final fraction = (gap - tolerance) / (limit - tolerance);
      final steps = (fraction * (difference > 0 ? 4 : 2)).round() + 1;
      _factor = 1 + difference.sign * steps * .05;
    }
    final speed = _factor == 1
        ? normalSpeed
        : (normalSpeed * _factor * 1000).round() / 1000;
    return (seek: false, speed: speed);
  }
}
