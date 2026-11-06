import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/player/player_events.dart';

void main() {
  group('PlayerEvent.tryParse', () {
    test('returns null for non-event lines', () {
      expect(PlayerEvent.tryParse('[info] loading foo'), isNull);
      expect(PlayerEvent.tryParse(''), isNull);
      expect(PlayerEvent.tryParse('HILLS_MPV_EVENT:'), isNull);
    });

    test('parses a file-loaded event', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":"file-loaded","time_pos":12.5,'
        '"media_title":"Ep 1","path":"http://x/stream.mkv","playlist_pos":0}',
      );
      expect(e, isNotNull);
      expect(e!.kind, PlayerEventKind.fileLoaded);
      expect(e.timePos, 12.5);
      expect(e.mediaTitle, 'Ep 1');
      expect(e.path, 'http://x/stream.mkv');
      expect(e.playlistPos, 0);
    });

    test('parses a pause event with bool', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":"pause","paused":true,"playlist_pos":0}',
      );
      expect(e!.kind, PlayerEventKind.pause);
      expect(e.paused, isTrue);
    });

    test('parses an end-file event with reason', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":"end-file","reason":"eof","time_pos":42.0}',
      );
      expect(e!.kind, PlayerEventKind.endFile);
      expect(e.reason, 'eof');
      expect(e.timePos, 42.0);
    });

    test('unknown event kind maps to unknown', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":"totally-new"}',
      );
      expect(e!.kind, PlayerEventKind.unknown);
    });

    test('malformed JSON returns null', () {
      expect(
        PlayerEvent.tryParse('HILLS_MPV_EVENT:{not json'),
        isNull,
      );
    });

    test('integer time_pos is read as double', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":"time-pos","time_pos":30}',
      );
      expect(e!.timePos, 30.0);
    });

    test('parses runtime audio and dual-subtitle track events', () {
      final audio = PlayerEvent.tryParse(
        '$kEventPrefix{"event":"audio-track","emby_index":2}',
      );
      final primary = PlayerEvent.tryParse(
        '$kEventPrefix{"event":"subtitle-track","emby_index":4}',
      );
      final secondary = PlayerEvent.tryParse(
        '$kEventPrefix{"event":"secondary-subtitle-track","emby_index":5}',
      );
      expect(audio?.kind, PlayerEventKind.audioTrack);
      expect(audio?.embyIndex, 2);
      expect(primary?.kind, PlayerEventKind.subtitleTrack);
      expect(primary?.embyIndex, 4);
      expect(secondary?.kind, PlayerEventKind.secondarySubtitleTrack);
      expect(secondary?.embyIndex, 5);
    });

    test('parses an item-changed event', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":"item-changed","item_id":"ep2",'
        '"media_source_id":"src2","play_session_id":"ps2",'
        '"play_method":"DirectStream","run_time_ticks":12000000000,'
        '"audio_index":1,"subtitle_index":-1}',
      );
      expect(e!.kind, PlayerEventKind.itemChanged);
      expect(e.itemId, 'ep2');
      expect(e.mediaSourceId, 'src2');
      expect(e.playSessionId, 'ps2');
      expect(e.playMethod, 'DirectStream');
      expect(e.runTimeTicks, 12000000000);
      expect(e.audioStreamIndex, 1);
      expect(e.subtitleStreamIndex, -1);
    });

    test('fields with the wrong type are treated as absent', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":"pause","paused":"yes",'
        '"time_pos":{"bad":1},"reason":7,"media_title":[],'
        '"emby_index":"nope","playlist_pos":"x"}',
      );
      expect(e, isNotNull);
      expect(e!.kind, PlayerEventKind.pause);
      expect(e.paused, isNull);
      expect(e.timePos, isNull);
      expect(e.reason, isNull);
      expect(e.mediaTitle, isNull);
      expect(e.embyIndex, isNull);
      expect(e.playlistPos, isNull);
    });

    test('a non-string event field still yields a safe event', () {
      final e = PlayerEvent.tryParse(
        'HILLS_MPV_EVENT:{"event":42,"time_pos":5.0}',
      );
      expect(e!.kind, PlayerEventKind.unknown);
      expect(e.timePos, 5.0);
    });

    test('parsePlayerEvents keeps streaming after malformed lines', () async {
      final lines = Stream<String>.fromIterable([
        '$kEventPrefix{"event":"time-pos","time_pos":1}',
        '$kEventPrefix{"event":"pause","paused":"not-bool","reason":[]}',
        '$kEventPrefix{not json',
        '$kEventPrefix{"event":"time-pos","time_pos":2}',
      ]);
      final events = await parsePlayerEvents(lines).toList();
      expect(events.map((e) => e.kind), [
        PlayerEventKind.timePos,
        PlayerEventKind.pause,
        PlayerEventKind.timePos,
      ]);
    });
  });
}
