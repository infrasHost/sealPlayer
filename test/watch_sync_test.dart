import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/player/watch_sync.dart';

void main() {
  test('defaults ignore small sends and both boundaries, even when paused', () {
    final sync = WatchSync(1.25)..configure(null, null);
    expect(sync.tolerance, 5);
    expect(sync.mode, SyncMode.smooth);
    for (final gap in [-5.0, -1.0, 0.0, .1, .5, 4.99, 5.0]) {
      expect(sync.follow(now: 0, difference: gap), (seek: false, speed: 1.25));
      expect(
        sync.follow(now: 0, difference: gap, paused: true, explicitSeek: true),
        (seek: false, speed: 1.25),
      );
    }
  });

  test(
    'speed depends on distance and stays steady until the inner boundary',
    () {
      final sync = WatchSync(1);
      double speed(double gap) => sync.follow(now: 0, difference: gap).speed;
      expect(speed(5.01), 1.05);
      expect(speed(15), 1.25);
      expect(speed(10), 1.15);
      expect(speed(5.01), 1.05);
      expect(speed(4.98), 1.05);
      expect(speed(2.01), 1.05);
      expect(speed(2), 1);
      expect(speed(4.99), 1);
      expect(speed(-5.01), .95);
      expect(speed(-15), .85);
      expect(speed(-2), 1);
      sync.normalSpeed = 1.5;
      expect(speed(15), 1.875);
      expect(sync.follow(now: 1, difference: 10, paused: true).speed, 1.5);
      expect(speed(-15), 1.275);
      sync.suspend();
      expect(speed(-4), 1.5);
    },
  );

  test('large gaps and explicit seeks align once despite new samples', () {
    final sync = WatchSync(1);
    expect(sync.follow(now: 0, difference: 15).seek, isFalse);
    expect(sync.follow(now: 1, difference: 15.01), (seek: true, speed: 1.0));
    expect(sync.follow(now: 1000, difference: -100).seek, isFalse);
    expect(sync.follow(now: 4000, difference: -200).seek, isFalse);
    expect(
      sync.follow(now: 4001, difference: -9, explicitSeek: true).seek,
      isTrue,
    );
    sync.configure('smooth', 15);
    expect(sync.follow(now: 8500, difference: -45).seek, isFalse);
    expect(sync.follow(now: 8501, difference: -46).seek, isTrue);
  });

  test('jump mode respects tolerance, manual cooldown and paused seeks', () {
    final sync = WatchSync(.75)..configure('jump', 1);
    expect(sync.follow(now: 0, difference: 1).seek, isFalse);
    sync.manualSeek(1);
    expect(sync.follow(now: 3000, difference: 20).seek, isFalse);
    expect(sync.follow(now: 3001, difference: -1.1, paused: true), (
      seek: true,
      speed: .75,
    ));
    expect(sync.follow(now: 3002, difference: 100).seek, isFalse);
    expect(sync.follow(now: 7001, difference: 100).seek, isTrue);
  });

  test('play/pause only restores the original rate and ignores every gap', () {
    final sync = WatchSync(1.25);
    expect(sync.follow(now: 0, difference: 12).speed, greaterThan(1.25));
    sync.configure('playPause', 2);
    for (final gap in [-600.0, -3.0, 0.0, 8.0, 3600.0]) {
      expect(sync.follow(now: 5000, difference: gap, explicitSeek: true), (
        seek: false,
        speed: 1.25,
      ));
    }
    sync.configure('unknown', -1);
    expect((sync.mode, sync.tolerance), (SyncMode.smooth, 1));
    sync.configure(null, 99);
    expect(sync.tolerance, 15);
  });
}
