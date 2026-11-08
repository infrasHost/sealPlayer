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

    test('parses a playback-error event with structured diagnostics', () {
      final e = PlayerEvent.tryParse(
        '$kEventPrefix{"event":"playback-error","stage":"load",'
        '"code":"load_timeout","message":"加载超时","mpv_error":"4",'
        '"attempt":2,"max_attempts":5,"elapsed_ms":15012,'
        '"display_kind":"Dolby Vision","hwdec":"no",'
        '"dovi_software_decode":true,'
        '"url":"https://x/stream.mkv?api_key=***",'
        '"video":{"Codec":"hevc","fields_present":["Codec"]}}',
      );
      expect(e, isNotNull);
      expect(e!.kind, PlayerEventKind.playbackError);
      expect(e.stage, 'load');
      expect(e.code, 'load_timeout');
      expect(e.message, '加载超时');
      expect(e.mpvError, '4');
      expect(e.attempt, 2);
      expect(e.maxAttempts, 5);
      expect(e.elapsedMs, 15012);
      expect(e.displayKind, 'Dolby Vision');
      expect(e.hwdec, 'no');
      expect(e.doviSoftwareDecode, isTrue);
      expect(e.url, 'https://x/stream.mkv?api_key=***');
      expect(e.video['Codec'], 'hevc');
      expect(e.video['fields_present'], ['Codec']);
    });

    test('playback-error tolerates missing and wrong-typed fields', () {
      final e = PlayerEvent.tryParse(
        '$kEventPrefix{"event":"playback-error","attempt":"n/a",'
        '"dovi_software_decode":1,"video":[],"message":42}',
      );
      expect(e!.kind, PlayerEventKind.playbackError);
      expect(e.attempt, isNull);
      expect(e.doviSoftwareDecode, isNull);
      expect(e.message, isNull);
      expect(e.video, isEmpty);
    });

    test('end-file carries the mpv error string', () {
      final e = PlayerEvent.tryParse(
        '$kEventPrefix{"event":"end-file","reason":"error",'
        '"error":"loading failed","time_pos":0}',
      );
      expect(e!.kind, PlayerEventKind.endFile);
      expect(e.reason, 'error');
      expect(e.mpvError, 'loading failed');
    });
  });
}
