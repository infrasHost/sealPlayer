library;

import 'dart:ui';

enum AppLocaleMode { system, zh, en }

enum StartupDestination { home, favorites, aggregate }

enum HardwareDecodeMode { autoSafe, autoCopySafe, d3d11vaCopy, off }

enum RendererPreset { balanced, quality, compatibility }

enum ImageQualityPreset { low, medium, high, original }

/// Settings that are shared by the Flutter shell and the native player.
class AppPreferences {
  const AppPreferences({
    this.localeMode = AppLocaleMode.system,
    this.accentValue = 0xFFA984D6,
    this.compactUi = false,
    this.closeToTray = false,
    this.startupDestination = StartupDestination.home,
    this.hideLibraries = false,
    this.hideContinueWatching = false,
    this.hideHero = false,
    this.showPosterRatings = false,
    this.searchMediaData = true,
    this.searchHistory = true,
    this.posterScale = 1.0,
    this.imageQuality = ImageQualityPreset.medium,
    this.dataCacheEnabled = true,
    this.imageCacheEnabled = true,
    this.dataCacheDays = 30,
    this.imageCacheDays = 30,
    this.player = const PlayerPreferences(),
    this.network = const NetworkPreferences(),
  });

  final AppLocaleMode localeMode;
  final int accentValue;
  final bool compactUi;
  final bool closeToTray;
  final StartupDestination startupDestination;
  final bool hideLibraries;
  final bool hideContinueWatching;
  final bool hideHero;
  final bool showPosterRatings;
  final bool searchMediaData;
  final bool searchHistory;
  final double posterScale;
  final ImageQualityPreset imageQuality;
  final bool dataCacheEnabled;
  final bool imageCacheEnabled;
  final int dataCacheDays;
  final int imageCacheDays;
  final PlayerPreferences player;
  final NetworkPreferences network;

  Color get accentColor => Color(accentValue);

  Locale? get locale => switch (localeMode) {
        AppLocaleMode.system => null,
        AppLocaleMode.zh => const Locale('zh'),
        AppLocaleMode.en => const Locale('en'),
      };

  AppPreferences copyWith({
    AppLocaleMode? localeMode,
    int? accentValue,
    bool? compactUi,
    bool? closeToTray,
    StartupDestination? startupDestination,
    bool? hideLibraries,
    bool? hideContinueWatching,
    bool? hideHero,
    bool? showPosterRatings,
    bool? searchMediaData,
    bool? searchHistory,
    double? posterScale,
    ImageQualityPreset? imageQuality,
    bool? dataCacheEnabled,
    bool? imageCacheEnabled,
    int? dataCacheDays,
    int? imageCacheDays,
    PlayerPreferences? player,
    NetworkPreferences? network,
  }) =>
      AppPreferences(
        localeMode: localeMode ?? this.localeMode,
        accentValue: accentValue ?? this.accentValue,
        compactUi: compactUi ?? this.compactUi,
        closeToTray: closeToTray ?? this.closeToTray,
        startupDestination: startupDestination ?? this.startupDestination,
        hideLibraries: hideLibraries ?? this.hideLibraries,
        hideContinueWatching: hideContinueWatching ?? this.hideContinueWatching,
        hideHero: hideHero ?? this.hideHero,
        showPosterRatings: showPosterRatings ?? this.showPosterRatings,
        searchMediaData: searchMediaData ?? this.searchMediaData,
        searchHistory: searchHistory ?? this.searchHistory,
        posterScale: posterScale ?? this.posterScale,
        imageQuality: imageQuality ?? this.imageQuality,
        dataCacheEnabled: dataCacheEnabled ?? this.dataCacheEnabled,
        imageCacheEnabled: imageCacheEnabled ?? this.imageCacheEnabled,
        dataCacheDays: dataCacheDays ?? this.dataCacheDays,
        imageCacheDays: imageCacheDays ?? this.imageCacheDays,
        player: player ?? this.player,
        network: network ?? this.network,
      );

  Map<String, dynamic> toJson() => {
        'localeMode': localeMode.name,
        'accentValue': accentValue,
        'compactUi': compactUi,
        'closeToTray': closeToTray,
        'startupDestination': startupDestination.name,
        'hideLibraries': hideLibraries,
        'hideContinueWatching': hideContinueWatching,
        'hideHero': hideHero,
        'showPosterRatings': showPosterRatings,
        'searchMediaData': searchMediaData,
        'searchHistory': searchHistory,
        'posterScale': posterScale,
        'imageQuality': imageQuality.name,
        'dataCacheEnabled': dataCacheEnabled,
        'imageCacheEnabled': imageCacheEnabled,
        'dataCacheDays': dataCacheDays,
        'imageCacheDays': imageCacheDays,
        'player': player.toJson(),
        'network': network.toJson(),
      };

  factory AppPreferences.fromJson(Map<String, dynamic> json) => AppPreferences(
        localeMode: _enumValue(AppLocaleMode.values, json['localeMode']) ??
            AppLocaleMode.system,
        accentValue: (json['accentValue'] as num?)?.toInt() ?? 0xFFA984D6,
        compactUi: json['compactUi'] as bool? ?? false,
        closeToTray: json['closeToTray'] as bool? ?? false,
        startupDestination:
            _enumValue(StartupDestination.values, json['startupDestination']) ??
                StartupDestination.home,
        hideLibraries: json['hideLibraries'] as bool? ?? false,
        hideContinueWatching: json['hideContinueWatching'] as bool? ?? false,
        hideHero: json['hideHero'] as bool? ?? false,
        showPosterRatings: json['showPosterRatings'] as bool? ?? false,
        searchMediaData: json['searchMediaData'] as bool? ?? true,
        searchHistory: json['searchHistory'] as bool? ?? true,
        posterScale: (json['posterScale'] as num?)?.toDouble() ?? 1.0,
        imageQuality:
            _enumValue(ImageQualityPreset.values, json['imageQuality']) ??
                ImageQualityPreset.medium,
        dataCacheEnabled: json['dataCacheEnabled'] as bool? ?? true,
        imageCacheEnabled: json['imageCacheEnabled'] as bool? ?? true,
        dataCacheDays: (json['dataCacheDays'] as num?)?.toInt() ?? 30,
        imageCacheDays: (json['imageCacheDays'] as num?)?.toInt() ?? 30,
        player: json['player'] is Map
            ? PlayerPreferences.fromJson(
                Map<String, dynamic>.from(json['player'] as Map),
              )
            : const PlayerPreferences(),
        network: json['network'] is Map
            ? NetworkPreferences.fromJson(
                Map<String, dynamic>.from(json['network'] as Map),
              )
            : const NetworkPreferences(),
      );
}

class NetworkPreferences {
  const NetworkPreferences({
    this.ignoreCertificateErrors = false,
    this.httpProxy = '',
  });

  final bool ignoreCertificateErrors;
  final String httpProxy;

  NetworkPreferences copyWith({
    bool? ignoreCertificateErrors,
    String? httpProxy,
  }) =>
      NetworkPreferences(
        ignoreCertificateErrors:
            ignoreCertificateErrors ?? this.ignoreCertificateErrors,
        httpProxy: httpProxy ?? this.httpProxy,
      );

  Map<String, dynamic> toJson() => {
        'ignoreCertificateErrors': ignoreCertificateErrors,
        'httpProxy': httpProxy,
      };

  factory NetworkPreferences.fromJson(Map<String, dynamic> json) =>
      NetworkPreferences(
        ignoreCertificateErrors:
            json['ignoreCertificateErrors'] as bool? ?? false,
        httpProxy: json['httpProxy'] as String? ?? '',
      );
}

class PlayerPreferences {
  const PlayerPreferences({
    this.hardwareDecode = HardwareDecodeMode.autoSafe,
    this.rendererPreset = RendererPreset.balanced,
    this.startFullscreen = false,
    this.hideShellDuringPlayback = false,
    this.preferredAudioLanguage = '',
    this.preferredSubtitleLanguage = 'zh',
    this.secondarySubtitles = false,
    this.preferredSecondarySubtitleLanguage = '',
    this.preferredVersions = '',
    this.skipIntro = false,
    this.seekForwardSeconds = 10,
    this.seekBackwardSeconds = 10,
    this.holdSpeed = 2.0,
    this.cacheMegabytes = 150,
    this.cacheSeconds = 30,
    this.forceStereo = false,
    this.stretchImageSubtitles = false,
    this.subtitleFontSize = 40,
    this.subtitleBorderSize = 2,
    this.extraMpvOptions = '',
  });

  final HardwareDecodeMode hardwareDecode;
  final RendererPreset rendererPreset;
  final bool startFullscreen;
  final bool hideShellDuringPlayback;
  final String preferredAudioLanguage;
  final String preferredSubtitleLanguage;
  final bool secondarySubtitles;
  final String preferredSecondarySubtitleLanguage;
  final String preferredVersions;
  final bool skipIntro;
  final int seekForwardSeconds;
  final int seekBackwardSeconds;
  final double holdSpeed;
  final int cacheMegabytes;
  final int cacheSeconds;
  final bool forceStereo;
  final bool stretchImageSubtitles;
  final int subtitleFontSize;
  final int subtitleBorderSize;
  final String extraMpvOptions;

  PlayerPreferences copyWith({
    HardwareDecodeMode? hardwareDecode,
    RendererPreset? rendererPreset,
    bool? startFullscreen,
    bool? hideShellDuringPlayback,
    String? preferredAudioLanguage,
    String? preferredSubtitleLanguage,
    bool? secondarySubtitles,
    String? preferredSecondarySubtitleLanguage,
    String? preferredVersions,
    bool? skipIntro,
    int? seekForwardSeconds,
    int? seekBackwardSeconds,
    double? holdSpeed,
    int? cacheMegabytes,
    int? cacheSeconds,
    bool? forceStereo,
    bool? stretchImageSubtitles,
    int? subtitleFontSize,
    int? subtitleBorderSize,
    String? extraMpvOptions,
  }) =>
      PlayerPreferences(
        hardwareDecode: hardwareDecode ?? this.hardwareDecode,
        rendererPreset: rendererPreset ?? this.rendererPreset,
        startFullscreen: startFullscreen ?? this.startFullscreen,
        hideShellDuringPlayback:
            hideShellDuringPlayback ?? this.hideShellDuringPlayback,
        preferredAudioLanguage:
            preferredAudioLanguage ?? this.preferredAudioLanguage,
        preferredSubtitleLanguage:
            preferredSubtitleLanguage ?? this.preferredSubtitleLanguage,
        secondarySubtitles: secondarySubtitles ?? this.secondarySubtitles,
        preferredSecondarySubtitleLanguage:
            preferredSecondarySubtitleLanguage ??
                this.preferredSecondarySubtitleLanguage,
        preferredVersions: preferredVersions ?? this.preferredVersions,
        skipIntro: skipIntro ?? this.skipIntro,
        seekForwardSeconds: seekForwardSeconds ?? this.seekForwardSeconds,
        seekBackwardSeconds: seekBackwardSeconds ?? this.seekBackwardSeconds,
        holdSpeed: holdSpeed ?? this.holdSpeed,
        cacheMegabytes: cacheMegabytes ?? this.cacheMegabytes,
        cacheSeconds: cacheSeconds ?? this.cacheSeconds,
        forceStereo: forceStereo ?? this.forceStereo,
        stretchImageSubtitles:
            stretchImageSubtitles ?? this.stretchImageSubtitles,
        subtitleFontSize: subtitleFontSize ?? this.subtitleFontSize,
        subtitleBorderSize: subtitleBorderSize ?? this.subtitleBorderSize,
        extraMpvOptions: extraMpvOptions ?? this.extraMpvOptions,
      );

  Map<String, dynamic> toJson() => {
        'hardwareDecode': hardwareDecode.name,
        'rendererPreset': rendererPreset.name,
        'startFullscreen': startFullscreen,
        'hideShellDuringPlayback': hideShellDuringPlayback,
        'preferredAudioLanguage': preferredAudioLanguage,
        'preferredSubtitleLanguage': preferredSubtitleLanguage,
        'secondarySubtitles': secondarySubtitles,
        'preferredSecondarySubtitleLanguage':
            preferredSecondarySubtitleLanguage,
        'preferredVersions': preferredVersions,
        'skipIntro': skipIntro,
        'seekForwardSeconds': seekForwardSeconds,
        'seekBackwardSeconds': seekBackwardSeconds,
        'holdSpeed': holdSpeed,
        'cacheMegabytes': cacheMegabytes,
        'cacheSeconds': cacheSeconds,
        'forceStereo': forceStereo,
        'stretchImageSubtitles': stretchImageSubtitles,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBorderSize': subtitleBorderSize,
        'extraMpvOptions': extraMpvOptions,
      };

  Map<String, dynamic> toPlayerJson() => {
        'hardwareDecode': switch (hardwareDecode) {
          HardwareDecodeMode.autoSafe => 'auto-safe',
          HardwareDecodeMode.autoCopySafe => 'auto-copy-safe',
          HardwareDecodeMode.d3d11vaCopy => 'd3d11va-copy',
          HardwareDecodeMode.off => 'no',
        },
        'rendererPreset': rendererPreset.name,
        'startFullscreen': startFullscreen,
        'preferredAudioLanguage': preferredAudioLanguage,
        'preferredSubtitleLanguage': preferredSubtitleLanguage,
        'secondarySubtitles': secondarySubtitles,
        'preferredSecondarySubtitleLanguage':
            preferredSecondarySubtitleLanguage,
        'skipIntro': skipIntro,
        'seekForwardSeconds': seekForwardSeconds,
        'seekBackwardSeconds': seekBackwardSeconds,
        'holdSpeed': holdSpeed,
        'cacheMegabytes': cacheMegabytes,
        'cacheSeconds': cacheSeconds,
        'forceStereo': forceStereo,
        'stretchImageSubtitles': stretchImageSubtitles,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBorderSize': subtitleBorderSize,
        'extraMpvOptions': parseSafeMpvOptions(extraMpvOptions),
      };

  factory PlayerPreferences.fromJson(Map<String, dynamic> json) =>
      PlayerPreferences(
        hardwareDecode:
            _enumValue(HardwareDecodeMode.values, json['hardwareDecode']) ??
                HardwareDecodeMode.autoSafe,
        rendererPreset:
            _enumValue(RendererPreset.values, json['rendererPreset']) ??
                RendererPreset.balanced,
        startFullscreen: json['startFullscreen'] as bool? ?? false,
        hideShellDuringPlayback:
            json['hideShellDuringPlayback'] as bool? ?? false,
        preferredAudioLanguage: json['preferredAudioLanguage'] as String? ?? '',
        preferredSubtitleLanguage:
            json['preferredSubtitleLanguage'] as String? ?? 'zh',
        secondarySubtitles: json['secondarySubtitles'] as bool? ?? false,
        preferredSecondarySubtitleLanguage:
            json['preferredSecondarySubtitleLanguage'] as String? ?? '',
        preferredVersions: json['preferredVersions'] as String? ?? '',
        skipIntro: json['skipIntro'] as bool? ?? false,
        seekForwardSeconds: (json['seekForwardSeconds'] as num?)?.toInt() ?? 10,
        seekBackwardSeconds:
            (json['seekBackwardSeconds'] as num?)?.toInt() ?? 10,
        holdSpeed: (json['holdSpeed'] as num?)?.toDouble() ?? 2.0,
        cacheMegabytes: (json['cacheMegabytes'] as num?)?.toInt() ?? 150,
        cacheSeconds: (json['cacheSeconds'] as num?)?.toInt() ?? 30,
        forceStereo: json['forceStereo'] as bool? ?? false,
        stretchImageSubtitles: json['stretchImageSubtitles'] as bool? ?? false,
        subtitleFontSize: (json['subtitleFontSize'] as num?)?.toInt() ?? 40,
        subtitleBorderSize: (json['subtitleBorderSize'] as num?)?.toInt() ?? 2,
        extraMpvOptions: json['extraMpvOptions'] as String? ?? '',
      );
}

const _reservedMpvOptions = <String>{
  'vo',
  'gpu-api',
  'gpu-context',
  'wid',
  'hwdec',
  'hwdec-codecs',
  'scale',
  'cscale',
  'dscale',
  'tscale',
  'deband',
  'video-sync',
  'interpolation',
  'vf',
  'video-filter',
  'glsl-shaders',
  'icc-profile',
  'target-colorspace-hint',
  'cache',
  'cache-secs',
  'demuxer-max-bytes',
  'demuxer-max-back-bytes',
  'audio-channels',
  'stretch-image-subs-to-screen',
  'sub-font-size',
  'sub-border-size',
  'alang',
  'slang',
  'http-proxy',
  'tls-verify',
  'scripts',
  'script',
  'load-script',
  'load-scripts',
  'script-opts',
  'input-ipc-server',
  'input-conf',
  'input-commands',
  'http-header-fields',
  'cookies',
  'cookies-file',
  'config-dir',
  'include',
  'log-file',
};

/// Parses `key=value` lines while protecting the embedded render and reporting
/// contract. Empty lines and `#` comments are ignored.
Map<String, String> parseSafeMpvOptions(String source) {
  final options = <String, String>{};
  for (final raw in source.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final separator = line.indexOf('=');
    if (separator <= 0) continue;
    final key = line.substring(0, separator).trim().toLowerCase();
    final value = line.substring(separator + 1).trim();
    if (key.isEmpty || value.isEmpty || _reservedMpvOptions.contains(key)) {
      continue;
    }
    if (!RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(key)) continue;
    options[key] = value;
  }
  return options;
}

T? _enumValue<T extends Enum>(List<T> values, Object? raw) {
  if (raw is! String) return null;
  for (final value in values) {
    if (value.name == raw) return value;
  }
  return null;
}
