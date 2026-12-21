import 'dart:convert';
// Player settings, and the mpv options and properties derived from them.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/log/app_log.dart';
import '../core/storage/app_storage.dart';
import '../core/storage/pref.dart';
import 'mpv/mpv_player.dart';
import 'playback_logic.dart';

final prefForward = Pref<double>('seek.forward', 5);
final prefRewind = Pref<double>('seek.rewind', 5);
final prefHoldRate = Pref<double>('seek.holdSpeed', 2);
final prefAutoplay = Pref('play.autoplay', true);
final prefCountdown = Pref('play.countdown', 10);
final prefVolumeMax = Pref<double>('play.volumeMax', 100);
final prefVolumeStep = Pref('play.volumeStep', 5);
final prefCacheMB = Pref<double>('player.cacheMB', 150);
final prefCacheSeconds = Pref<double>('player.cacheSeconds', 30);
final prefWatchedPercent = Pref<double>('sync.watchedAt', 85);

/// Empty means the "Seal Player" folder in the user's Pictures.
final prefScreenshotDir = Pref<String>('screenshotDir', '');
final prefScreenshotFormat = Pref<String>('screenshotFormat', 'png');
final prefScreenshotSubtitles = Pref<bool>('screenshotSubtitles', true);

// ponytail: assumes Pictures is at its default place under the user profile. Ask the shell
// (SHGetKnownFolderPath) if users with a relocated Pictures folder report it.
String defaultScreenshotDir() => '${Platform.environment['USERPROFILE']}\\Pictures\\Seal Player';

// Subtitle style. Applies to text subtitles; ASS subtitles keep their own styling.
final prefSubFontSize = Pref<double>('sub.fontSize', 40);
final prefSubScale = Pref<double>('sub.scale', 1);
final prefSubPos = Pref<double>('sub.pos', 100);
final prefSecondarySubPos = Pref<double>('sub.secondaryPos', 0);
final prefSubFont = Pref<String>('sub.font', '');
final prefSubBold = Pref<bool>('sub.bold', false);
final prefSubColor = Pref<int>('sub.color', 0xFFFFFFFF);
final prefSubBorderSize = Pref<double>('sub.borderSize', 2);
final prefSubBorderColor = Pref<int>('sub.borderColor', 0xFF000000);
final prefSubShadow = Pref<double>('sub.shadow', 0);
final prefSubShadowColor = Pref<int>('sub.shadowColor', 0x80000000);

/// Every subtitle style setting, for "reset to defaults".
final subtitleStylePrefs = <Pref<Object>>[
  prefSubFontSize, prefSubScale, prefSubPos, prefSecondarySubPos, prefSubFont, prefSubBold, //
  prefSubColor, prefSubBorderSize, prefSubBorderColor, prefSubShadow, prefSubShadowColor,
];

final prefAudioDevice = Pref<String>('audio.device', 'auto');
final prefAudioPassthrough = Pref<bool>('audio.passthrough', false);
final prefAudioExclusive = Pref<bool>('audio.exclusive', false);

/// Live TV plays the channel's own address when it has one, instead of the server's stream.
final prefLiveDirect = Pref<bool>('live.direct', false);

/// Extra mpv options in mpv.conf syntax, typed by the user.
final prefMpvConf = Pref<String>('mpvConf', '');

String _color(int argb) => '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// The subtitle style as mpv properties. Valid both as startup options and at run time.
final subtitleStyleProvider = Provider<Map<String, String>>((ref) {
  T get<T>(Pref<T> pref) => ref.watch(pref.provider);
  final font = get(prefSubFont).trim();
  return {
    'sub-font-size': '${get(prefSubFontSize)}',
    'sub-scale': '${get(prefSubScale)}',
    'sub-pos': '${get(prefSubPos)}',
    'secondary-sub-pos': '${get(prefSecondarySubPos)}',
    'sub-font': font.isEmpty ? 'sans-serif' : font,
    'sub-bold': get(prefSubBold) ? 'yes' : 'no',
    'sub-color': _color(get(prefSubColor)),
    'sub-border-size': '${get(prefSubBorderSize)}',
    'sub-border-color': _color(get(prefSubBorderColor)),
    'sub-shadow-offset': '${get(prefSubShadow)}',
    'sub-shadow-color': _color(get(prefSubShadowColor)),
  };
});

/// Fonts the user added for subtitles; mpv looks here before the system fonts.
String subtitleFontsDir(String supportDir) => '$supportDir\\fonts';

/// Downloaded subtitles, one folder per item.
String subtitleFilesDir(String supportDir, [String? account]) => '$supportDir/subtitles${account == null ? '' : '/${base64Url.encode(utf8.encode(account))}'}';

String versionKey(String? account, String item) => account == null ? 'version.$item' : 'version.${Uri.encodeComponent(account)}|$item';

/// Formats a receiver that does bitstream passthrough can decode itself.
const passthroughCodecs = 'ac3,eac3,dts-hd,truehd';

/// mpv options from the settings, applied when a player is created.
final playerOptionsProvider = Provider<Map<String, String>>((ref) {
  final mb = ref.watch(prefCacheMB.provider).round().clamp(100, 2048);
  return {
      'volume-max': '${ref.watch(prefVolumeMax.provider).round().clamp(100, 150)}',
      'demuxer-max-bytes': '${mb}MiB',
      'demuxer-max-back-bytes': '${mb ~/ 2}MiB',
      'cache-secs': '${ref.watch(prefCacheSeconds.provider).round().clamp(30, 1200)}',
      ...ref.watch(subtitleStyleProvider),
      // The subtitle author's styling and positioning are left alone.
      'sub-ass-override': 'no',
      'sub-fonts-dir': subtitleFontsDir(ref.watch(supportDirProvider)),
      'audio-device': ref.watch(prefAudioDevice.provider),
      'audio-spdif': ref.watch(prefAudioPassthrough.provider) ? passthroughCodecs : '',
      'audio-exclusive': ref.watch(prefAudioExclusive.provider) ? 'yes' : 'no',
  };
});

final userMpvConfProvider = Provider((ref) => parseMpvConf(ref.watch(prefMpvConf.provider)));

/// Audio outputs as mpv names them, for the device setting. Empty when mpv cannot be loaded.
final audioDevicesProvider = FutureProvider<List<({String name, String description})>>((ref) async {
  try {
    final player = MpvPlayer(const {'vo': 'null', 'idle': 'yes'});
    try {
      final count = int.tryParse(player.getProperty('audio-device-list/count') ?? '') ?? 0;
      return [
        for (var i = 0; i < count; i++)
          (
            name: player.getProperty('audio-device-list/$i/name') ?? '',
            description: player.getProperty('audio-device-list/$i/description') ?? '',
          ),
      ];
    } finally {
      await player.dispose();
    }
  } on Object catch (error) {
    AppLog.error('could not list audio devices', error);
    return const [];
  }
});

/// The version of the bundled mpv, for the About section. Empty when mpv cannot be loaded.
final mpvVersionProvider = FutureProvider<String>((ref) async {
  try {
    final player = MpvPlayer(const {'vo': 'null', 'idle': 'yes'});
    try {
      return player.getProperty('mpv-version') ?? '';
    } finally {
      await player.dispose();
    }
  } on Object catch (error) {
    AppLog.error('could not read the mpv version', error);
    return '';
  }
});
