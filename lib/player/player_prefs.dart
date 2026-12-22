import 'dart:convert';
// Player settings, and the mpv options and properties derived from them.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/log/app_log.dart';
import '../core/storage/app_storage.dart';
import '../core/storage/pref.dart';
import 'disk_cache.dart';
import 'mpv/mpv_player.dart';
import 'playback_logic.dart';

final prefForward = Pref<double>('seek.forward', 5);
final prefRewind = Pref<double>('seek.rewind', 5);
final prefHoldRate = Pref<double>('seek.holdSpeed', 2);
final prefPreloadNext = Pref('play.preloadNext', false);
final prefAutoplay = Pref('play.autoplay', true);
final prefCountdown = Pref('play.countdown', 10);
final prefVolumeMax = Pref<double>('play.volumeMax', 100);
final prefVolumeStep = Pref('play.volumeStep', 5);
final prefCacheMB = Pref<double>('player.cacheMB', 150);
final prefCacheSeconds = Pref<double>('player.cacheSeconds', 30);
final prefWatchedPercent = Pref<double>('sync.watchedAt', 85);

final prefHwdec = Pref('video.decode', 'auto-safe');
final prefVideoOutput = Pref('video.output', 'gpu-next');
final prefAdapter = Pref('video.adapter', '');
final prefHdr = Pref('video.hdr', true);
final prefFastDecode = Pref('video.fast', false);
final prefStretchSubs = Pref('sub.stretch', false);
final prefStereo = Pref('audio.stereo', false);
final prefRememberZoom = Pref('video.rememberZoom', false);
final prefZoom = Pref('video.zoom', 'fit');
final prefFullscreen = Pref('play.fullscreen', false);
final prefVersionRules = Pref('play.versions', '');
final prefSecondary = Pref('sub.secondary', false);
final prefSecondaryLanguage = Pref('sub.secondaryLanguage', '');
final prefIntro = Pref('play.intro', 'button');
final prefCredits = Pref('play.credits', 'button');
final prefSeekPreview = Pref('play.seekPreview', true);
final prefChapterMarks = Pref('play.chapterMarks', true);
final prefPlayerLogging = Pref('play.logging', false);
final prefAssOverride = Pref('sub.assOverride', 'no');
final prefSecondAssOverride = Pref('sub.secondAssOverride', 'no');

/// Empty means the "Seal Player" folder in the user's Pictures.
final prefScreenshotDir = Pref<String>('screenshotDir', '');
final prefScreenshotFormat = Pref<String>('screenshotFormat', 'png');
final prefScreenshotSubtitles = Pref<bool>('screenshotSubtitles', true);

// ponytail: assumes Pictures is at its default place under the user profile. Ask the shell
// (SHGetKnownFolderPath) if users with a relocated Pictures folder report it.
String defaultScreenshotDir() => '${Platform.environment['USERPROFILE']}\\Pictures\\Seal Player';

// Subtitle style. ASS/SSA overrides are configured for each line separately.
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
  String override(Pref<String> pref) {
    final mode = get(pref);
    return const {'no','scale','yes','force','strip'}.contains(mode) ? mode : pref.fallback;
  }
  return {
    'sub-ass-override': override(prefAssOverride),
    'secondary-sub-ass-override': override(prefSecondAssOverride),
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
  final hwdec = ref.watch(prefHwdec.provider);
  final stereo = ref.watch(prefStereo.provider);
  final mb = ref.watch(prefCacheMB.provider).round().clamp(100, 2048);
  return {
      'volume-max': '${ref.watch(prefVolumeMax.provider).round().clamp(100, 150)}',
      'demuxer-max-bytes': '${mb}MiB',
      'demuxer-max-back-bytes': '${mb ~/ 2}MiB',
      'cache-secs': '${ref.watch(prefCacheSeconds.provider).round().clamp(30, 1200)}',
      if (ref.watch(prefDiskGB.provider) >= 1) ...{
        'cache-on-disk': 'yes',
        'demuxer-cache-dir': ref.watch(diskDirectoryProvider),
        'demuxer-cache-unlink-files': 'whendone',
      },
      ...ref.watch(subtitleStyleProvider),
      'hwdec': const {'auto-safe','d3d11va','d3d11va-copy','no'}.contains(hwdec) ? hwdec : 'auto-safe',
      'vo': ref.watch(prefVideoOutput.provider) == 'gpu' ? 'gpu' : 'gpu-next',
      'target-colorspace-hint': ref.watch(prefHdr.provider) ? 'yes' : 'no',
      'vd-lavc-fast': ref.watch(prefFastDecode.provider) ? 'yes' : 'no',
      'stretch-image-subs-to-screen': ref.watch(prefStretchSubs.provider) ? 'yes' : 'no',
      if (stereo) 'audio-channels': 'stereo',
      'sub-fonts-dir': subtitleFontsDir(ref.watch(supportDirProvider)),
      'audio-device': ref.watch(prefAudioDevice.provider),
      'audio-spdif': !stereo && ref.watch(prefAudioPassthrough.provider) ? passthroughCodecs : '',
      'audio-exclusive': ref.watch(prefAudioExclusive.provider) ? 'yes' : 'no',
  };
});

final userMpvConfProvider = Provider((ref) => parseMpvConf(ref.watch(prefMpvConf.provider)));

Future<List<String>> videoAdapters() async {
  try {
    final names = await const MethodChannel('sealplayer/video_host').invokeListMethod<String>('adapters');
    return (names ?? const <String>[]).where((name) => name.isNotEmpty && name != 'Microsoft Basic Render Driver').toSet().toList();
  } on PlatformException {
    return const [];
  } on MissingPluginException {
    return const [];
  }
}

final videoAdaptersProvider = FutureProvider.autoDispose((ref) => videoAdapters());

// Re-check the hardware at player creation, including after unplugging an external GPU.
Future<Map<String, String>> adapterOptions(String selected) async {
  if (selected.isEmpty || !(await videoAdapters()).contains(selected)) return const {};
  return {'d3d11-adapter': selected};
}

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
