library;

import 'dart:ui';

import 'backup.dart';

enum AppLocaleMode { system, zh, en }

/// Dark / light / follow the OS.
enum AppThemeMode { system, dark, light }

enum StartupDestination { home, favorites, aggregate }

enum HardwareDecodeMode { autoSafe, autoCopySafe, d3d11vaCopy, off }

enum RendererPreset { balanced, quality, compatibility }

/// Which display mode wins when the same content could be presented in
/// several ways (reference player: 杜比视界优先 / HDR优先 / SDR优先).
enum DisplayPriority { auto, dolbyVision, hdr, sdr }

/// mpv's `--target-colorspace-hint`: HDR passthrough metadata.
enum HdrPassthrough { auto, on, off }

enum ImageQualityPreset { low, medium, high, original }

/// What the player does when an intro / outro range is known (Emby chapter
/// markers, or a per-series configuration made inside the player).
enum IntroSkipMode { off, showButton, autoSkip }

/// Settings that are shared by the Flutter shell and the native player.
class AppPreferences {
  const AppPreferences({
    this.localeMode = AppLocaleMode.system,
    this.themeMode = AppThemeMode.dark,
    this.accentValue = 0xFFA984D6,
    this.compactUi = false,
    this.closeToTray = false,
    this.checkUpdatesOnStartup = true,
    this.showPrivateServers = true,
    this.startupDestination = StartupDestination.home,
    this.hideLibraries = false,
    this.hideContinueWatching = false,
    this.hideHero = false,
    this.recommendFilter = '',
    this.showPosterRatings = false,
    this.showLastPlayedDate = true,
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
    this.externalPlayers = const ExternalPlayerPreferences(),
    this.trakt = const TraktPreferences(),
    this.backupSettings = false,
    this.backupWebDav = const WebDavBackupConfig(),
  });

  final AppLocaleMode localeMode;
  final AppThemeMode themeMode;
  final int accentValue;
  final bool compactUi;
  final bool closeToTray;

  /// Ask GitHub for a newer release once per launch.
  final bool checkUpdatesOnStartup;

  /// Whether servers marked private are listed (sidebar, aggregate, search).
  final bool showPrivateServers;
  final StartupDestination startupDestination;
  final bool hideLibraries;
  final bool hideContinueWatching;

  /// Hide the home page's daily recommendations (reference: 隐藏每日推荐).
  final bool hideHero;

  /// One official rating or genre per line; matching titles never show up in
  /// the daily recommendations (reference: 每日推荐过滤).
  final String recommendFilter;
  final bool showPosterRatings;

  /// Detail page: show when the item was last played.
  final bool showLastPlayedDate;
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
  final ExternalPlayerPreferences externalPlayers;

  /// Trakt account sync (reference: 支持Trakt同步).
  final TraktPreferences trakt;

  /// Include the local settings in backups (reference: 同时备份本机设置).
  final bool backupSettings;

  /// WebDAV target for backups (reference: WebDAV配置).
  final WebDavBackupConfig backupWebDav;

  Color get accentColor => Color(accentValue);

  Locale? get locale => switch (localeMode) {
        AppLocaleMode.system => null,
        AppLocaleMode.zh => const Locale('zh'),
        AppLocaleMode.en => const Locale('en'),
      };

  AppPreferences copyWith({
    AppLocaleMode? localeMode,
    AppThemeMode? themeMode,
    int? accentValue,
    bool? compactUi,
    bool? closeToTray,
    bool? checkUpdatesOnStartup,
    bool? showPrivateServers,
    StartupDestination? startupDestination,
    bool? hideLibraries,
    bool? hideContinueWatching,
    bool? hideHero,
    String? recommendFilter,
    bool? showPosterRatings,
    bool? showLastPlayedDate,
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
    ExternalPlayerPreferences? externalPlayers,
    TraktPreferences? trakt,
    bool? backupSettings,
    WebDavBackupConfig? backupWebDav,
  }) =>
      AppPreferences(
        localeMode: localeMode ?? this.localeMode,
        themeMode: themeMode ?? this.themeMode,
        accentValue: accentValue ?? this.accentValue,
        compactUi: compactUi ?? this.compactUi,
        closeToTray: closeToTray ?? this.closeToTray,
        checkUpdatesOnStartup:
            checkUpdatesOnStartup ?? this.checkUpdatesOnStartup,
        showPrivateServers: showPrivateServers ?? this.showPrivateServers,
        startupDestination: startupDestination ?? this.startupDestination,
        hideLibraries: hideLibraries ?? this.hideLibraries,
        hideContinueWatching: hideContinueWatching ?? this.hideContinueWatching,
        hideHero: hideHero ?? this.hideHero,
        recommendFilter: recommendFilter ?? this.recommendFilter,
        showPosterRatings: showPosterRatings ?? this.showPosterRatings,
        showLastPlayedDate: showLastPlayedDate ?? this.showLastPlayedDate,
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
        externalPlayers: externalPlayers ?? this.externalPlayers,
        trakt: trakt ?? this.trakt,
        backupSettings: backupSettings ?? this.backupSettings,
        backupWebDav: backupWebDav ?? this.backupWebDav,
      );

  Map<String, dynamic> toJson() => {
        'localeMode': localeMode.name,
        'themeMode': themeMode.name,
        'accentValue': accentValue,
        'compactUi': compactUi,
        'closeToTray': closeToTray,
        'checkUpdatesOnStartup': checkUpdatesOnStartup,
        'showPrivateServers': showPrivateServers,
        'startupDestination': startupDestination.name,
        'hideLibraries': hideLibraries,
        'hideContinueWatching': hideContinueWatching,
        'hideHero': hideHero,
        'recommendFilter': recommendFilter,
        'showPosterRatings': showPosterRatings,
        'showLastPlayedDate': showLastPlayedDate,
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
        'externalPlayers': externalPlayers.toJson(),
        'trakt': trakt.toJson(),
        'backupSettings': backupSettings,
        'backupWebDav': backupWebDav.toJson(),
      };

  factory AppPreferences.fromJson(Map<String, dynamic> json) => AppPreferences(
        localeMode: _enumValue(AppLocaleMode.values, json['localeMode']) ??
            AppLocaleMode.system,
        themeMode: _enumValue(AppThemeMode.values, json['themeMode']) ??
            AppThemeMode.dark,
        accentValue: (json['accentValue'] as num?)?.toInt() ?? 0xFFA984D6,
        compactUi: json['compactUi'] as bool? ?? false,
        closeToTray: json['closeToTray'] as bool? ?? false,
        checkUpdatesOnStartup: json['checkUpdatesOnStartup'] as bool? ?? true,
        showPrivateServers: json['showPrivateServers'] as bool? ?? true,
        startupDestination:
            _enumValue(StartupDestination.values, json['startupDestination']) ??
                StartupDestination.home,
        hideLibraries: json['hideLibraries'] as bool? ?? false,
        hideContinueWatching: json['hideContinueWatching'] as bool? ?? false,
        hideHero: json['hideHero'] as bool? ?? false,
        recommendFilter: json['recommendFilter'] as String? ?? '',
        showPosterRatings: json['showPosterRatings'] as bool? ?? false,
        showLastPlayedDate: json['showLastPlayedDate'] as bool? ?? true,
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
        externalPlayers: json['externalPlayers'] is Map
            ? ExternalPlayerPreferences.fromJson(
                Map<String, dynamic>.from(json['externalPlayers'] as Map),
              )
            : const ExternalPlayerPreferences(),
        trakt: json['trakt'] is Map
            ? TraktPreferences.fromJson(
                Map<String, dynamic>.from(json['trakt'] as Map),
              )
            : const TraktPreferences(),
        backupSettings: json['backupSettings'] as bool? ?? false,
        backupWebDav: json['backupWebDav'] is Map
            ? WebDavBackupConfig.fromJson(
                Map<String, dynamic>.from(json['backupWebDav'] as Map),
              )
            : const WebDavBackupConfig(),
      );
}

/// External mpv offered on the detail page next to the built-in player
/// (reference: 外部播放器). An empty path means "find mpv.exe on PATH".
class ExternalPlayerPreferences {
  const ExternalPlayerPreferences({
    this.mpvEnabled = false,
    this.mpvPath = '',
    this.mpvUseSystemProxy = false,
  });

  final bool mpvEnabled;
  final String mpvPath;

  /// Pass the Windows system proxy to external mpv as `--http-proxy`.
  final bool mpvUseSystemProxy;

  ExternalPlayerPreferences copyWith({
    bool? mpvEnabled,
    String? mpvPath,
    bool? mpvUseSystemProxy,
  }) =>
      ExternalPlayerPreferences(
        mpvEnabled: mpvEnabled ?? this.mpvEnabled,
        mpvPath: mpvPath ?? this.mpvPath,
        mpvUseSystemProxy: mpvUseSystemProxy ?? this.mpvUseSystemProxy,
      );

  Map<String, dynamic> toJson() => {
        'mpvEnabled': mpvEnabled,
        'mpvPath': mpvPath,
        'mpvUseSystemProxy': mpvUseSystemProxy,
      };

  factory ExternalPlayerPreferences.fromJson(Map<String, dynamic> json) =>
      ExternalPlayerPreferences(
        mpvEnabled: json['mpvEnabled'] as bool? ?? false,
        mpvPath: json['mpvPath'] as String? ?? '',
        mpvUseSystemProxy: json['mpvUseSystemProxy'] as bool? ?? false,
      );
}

/// Trakt account sync (reference: 支持Trakt同步 / 将标记为已观看状态同步至
/// Trakt).
///
/// [clientId] belongs to the OAuth application the user created at
/// trakt.tv/oauth/applications; the issued access token is kept separately in
/// the secure token store, never in the preferences. Trakt deprecated the
/// client secret for desktop apps, so it is not asked for.
class TraktPreferences {
  const TraktPreferences({
    this.enabled = false,
    this.clientId = '',
    this.watchedThreshold = 90,
  });

  /// Mirror the watched state to Trakt (reference: enableTraktSync).
  final bool enabled;
  final String clientId;

  /// How much of an item has to be played before it counts as watched
  /// (reference: traktWatchedThreshold), in percent.
  final int watchedThreshold;

  TraktPreferences copyWith({
    bool? enabled,
    String? clientId,
    int? watchedThreshold,
  }) =>
      TraktPreferences(
        enabled: enabled ?? this.enabled,
        clientId: clientId ?? this.clientId,
        watchedThreshold: watchedThreshold ?? this.watchedThreshold,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'clientId': clientId,
        'watchedThreshold': watchedThreshold,
      };

  factory TraktPreferences.fromJson(Map<String, dynamic> json) =>
      TraktPreferences(
        enabled: json['enabled'] as bool? ?? false,
        clientId: json['clientId'] as String? ?? '',
        watchedThreshold: (json['watchedThreshold'] as num?)?.toInt() ?? 90,
      );
}

class NetworkPreferences {
  const NetworkPreferences({
    this.ignoreCertificateErrors = false,
    this.httpProxy = '',
    this.http2Enabled = true,
  });

  final bool ignoreCertificateErrors;
  final String httpProxy;

  /// Ask the player to negotiate HTTP/2 for its own Emby requests
  /// (reference: 使用HTTP/2协议). The media stream itself is fetched by
  /// mpv, which cannot speak HTTP/2 (no libcurl), so this only affects the
  /// player's API calls.
  final bool http2Enabled;

  NetworkPreferences copyWith({
    bool? ignoreCertificateErrors,
    String? httpProxy,
    bool? http2Enabled,
  }) =>
      NetworkPreferences(
        ignoreCertificateErrors:
            ignoreCertificateErrors ?? this.ignoreCertificateErrors,
        httpProxy: httpProxy ?? this.httpProxy,
        http2Enabled: http2Enabled ?? this.http2Enabled,
      );

  Map<String, dynamic> toJson() => {
        'ignoreCertificateErrors': ignoreCertificateErrors,
        'httpProxy': httpProxy,
        'http2Enabled': http2Enabled,
      };

  factory NetworkPreferences.fromJson(Map<String, dynamic> json) =>
      NetworkPreferences(
        ignoreCertificateErrors:
            json['ignoreCertificateErrors'] as bool? ?? false,
        httpProxy: json['httpProxy'] as String? ?? '',
        http2Enabled: json['http2Enabled'] as bool? ?? true,
      );
}

/// Subtitle appearance beyond size/border, mirrored 1:1 onto mpv `sub-*`
/// options by the player. Editable both here and inside the player (the
/// player reports changes back via a `settings-changed` event).
class SubtitleStyle {
  const SubtitleStyle({
    this.font = '',
    this.position = 100,
    this.shadowOffset = 0,
    this.scale = 1.0,
    this.bold = false,
    this.assOverride = 'force',
    this.color = '#FFFFFFFF',
    this.borderColor = '#FF000000',
    this.shadowColor = '#80000000',
    this.secondaryPosition = 0,
    this.secondaryAssOverride = 'force',
  });

  /// mpv `sub-font` family name; empty = mpv default.
  final String font;

  /// mpv `sub-pos` 0–150 (100 = bottom edge).
  final int position;

  /// mpv `sub-shadow-offset` 0–20.
  final int shadowOffset;

  /// mpv `sub-scale` 0.1–3.0.
  final double scale;
  final bool bold;

  /// mpv `sub-ass-override`: no / yes / scale / force / strip.
  final String assOverride;

  /// `#AARRGGBB` colours for `sub-color` / `sub-border-color` /
  /// `sub-shadow-color`.
  final String color;
  final String borderColor;
  final String shadowColor;

  /// mpv `secondary-sub-pos` (0 = top edge) and
  /// `secondary-sub-ass-override`.
  final int secondaryPosition;
  final String secondaryAssOverride;

  static const assOverrideValues = ['no', 'yes', 'scale', 'force', 'strip'];

  SubtitleStyle copyWith({
    String? font,
    int? position,
    int? shadowOffset,
    double? scale,
    bool? bold,
    String? assOverride,
    String? color,
    String? borderColor,
    String? shadowColor,
    int? secondaryPosition,
    String? secondaryAssOverride,
  }) =>
      SubtitleStyle(
        font: font ?? this.font,
        position: position ?? this.position,
        shadowOffset: shadowOffset ?? this.shadowOffset,
        scale: scale ?? this.scale,
        bold: bold ?? this.bold,
        assOverride: assOverride ?? this.assOverride,
        color: color ?? this.color,
        borderColor: borderColor ?? this.borderColor,
        shadowColor: shadowColor ?? this.shadowColor,
        secondaryPosition: secondaryPosition ?? this.secondaryPosition,
        secondaryAssOverride: secondaryAssOverride ?? this.secondaryAssOverride,
      );

  Map<String, dynamic> toJson() => {
        'font': font,
        'position': position,
        'shadowOffset': shadowOffset,
        'scale': scale,
        'bold': bold,
        'assOverride': assOverride,
        'color': color,
        'borderColor': borderColor,
        'shadowColor': shadowColor,
        'secondaryPosition': secondaryPosition,
        'secondaryAssOverride': secondaryAssOverride,
      };

  /// Keys as they travel in `playbackOptions` (and come back from the player
  /// in `settings-changed`).
  Map<String, dynamic> toPlayerJson() => {
        'subtitleFont': font,
        'subtitlePosition': position,
        'subtitleShadowOffset': shadowOffset,
        'subtitleScale': scale,
        'subtitleBold': bold,
        'subtitleAssOverride': assOverride,
        'subtitleColor': color,
        'subtitleBorderColor': borderColor,
        'subtitleShadowColor': shadowColor,
        'secondarySubtitlePosition': secondaryPosition,
        'secondarySubtitleAssOverride': secondaryAssOverride,
      };

  /// Merge player-side keys (see [toPlayerJson]); unknown keys are ignored.
  SubtitleStyle mergePlayerJson(Map<String, dynamic> json) => SubtitleStyle(
        font: json['subtitleFont'] as String? ?? font,
        position: (json['subtitlePosition'] as num?)?.toInt() ?? position,
        shadowOffset:
            (json['subtitleShadowOffset'] as num?)?.toInt() ?? shadowOffset,
        scale: (json['subtitleScale'] as num?)?.toDouble() ?? scale,
        bold: json['subtitleBold'] as bool? ?? bold,
        assOverride: _assOverride(json['subtitleAssOverride']) ?? assOverride,
        color: json['subtitleColor'] as String? ?? color,
        borderColor: json['subtitleBorderColor'] as String? ?? borderColor,
        shadowColor: json['subtitleShadowColor'] as String? ?? shadowColor,
        secondaryPosition:
            (json['secondarySubtitlePosition'] as num?)?.toInt() ??
                secondaryPosition,
        secondaryAssOverride:
            _assOverride(json['secondarySubtitleAssOverride']) ??
                secondaryAssOverride,
      );

  factory SubtitleStyle.fromJson(Map<String, dynamic> json) => SubtitleStyle(
        font: json['font'] as String? ?? '',
        position: (json['position'] as num?)?.toInt() ?? 100,
        shadowOffset: (json['shadowOffset'] as num?)?.toInt() ?? 0,
        scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
        bold: json['bold'] as bool? ?? false,
        assOverride: _assOverride(json['assOverride']) ?? 'force',
        color: json['color'] as String? ?? '#FFFFFFFF',
        borderColor: json['borderColor'] as String? ?? '#FF000000',
        shadowColor: json['shadowColor'] as String? ?? '#80000000',
        secondaryPosition: (json['secondaryPosition'] as num?)?.toInt() ?? 0,
        secondaryAssOverride:
            _assOverride(json['secondaryAssOverride']) ?? 'force',
      );

  static String? _assOverride(Object? value) {
    final v = (value as String?)?.toLowerCase();
    return v != null && assOverrideValues.contains(v) ? v : null;
  }
}

/// Remembered player window placement (reported by the player, restored on
/// the next launch).
class PlayerWindowGeometry {
  const PlayerWindowGeometry({
    this.x = 0,
    this.y = 0,
    this.width = 0,
    this.height = 0,
    this.maximized = false,
  });

  final int x;
  final int y;
  final int width;
  final int height;
  final bool maximized;

  bool get isValid => width > 0 && height > 0;

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'maximized': maximized,
      };

  factory PlayerWindowGeometry.fromJson(Map<String, dynamic> json) =>
      PlayerWindowGeometry(
        x: (json['x'] as num?)?.toInt() ?? 0,
        y: (json['y'] as num?)?.toInt() ?? 0,
        width: (json['width'] as num?)?.toInt() ?? 0,
        height: (json['height'] as num?)?.toInt() ?? 0,
        maximized: json['maximized'] as bool? ?? false,
      );
}

class PlayerPreferences {
  const PlayerPreferences({
    this.hardwareDecode = HardwareDecodeMode.autoSafe,
    this.rendererPreset = RendererPreset.balanced,
    this.displayPriority = DisplayPriority.auto,
    this.hdrPassthrough = HdrPassthrough.auto,
    this.doviSoftwareDecode = true,
    this.startFullscreen = false,
    this.hideShellDuringPlayback = false,
    this.preferredAudioLanguage = '',
    this.preferredSubtitleLanguage = 'zh',
    this.secondarySubtitles = false,
    this.preferredSecondarySubtitleLanguage = '',
    this.preferredVersions = '',
    this.introSkipMode = IntroSkipMode.showButton,
    this.seekForwardSeconds = 10,
    this.seekBackwardSeconds = 10,
    this.holdSpeed = 2.0,
    this.cacheMegabytes = 150,
    this.cacheSeconds = 30,
    this.diskCacheEnabled = false,
    this.diskCacheMegabytes = 512,
    this.strmDirectLinkPlay = false,
    this.tvChannelDirectLinkPlay = false,
    this.forceStereo = false,
    this.stretchImageSubtitles = false,
    this.mpvLogEnabled = false,
    this.subtitleFontSize = 40,
    this.subtitleBorderSize = 2,
    this.subtitleStyle = const SubtitleStyle(),
    this.volume = 100,
    this.windowGeometry = const PlayerWindowGeometry(),
    this.extraMpvOptions = '',
    this.openSubtitlesApiKey = '',
    this.assrtToken = '',
  });

  final HardwareDecodeMode hardwareDecode;
  final RendererPreset rendererPreset;

  /// Which display mode the player aims at (SDR / HDR / Dolby Vision).
  final DisplayPriority displayPriority;

  /// HDR passthrough metadata (`--target-colorspace-hint`).
  final HdrPassthrough hdrPassthrough;

  /// Dolby Vision: decode in software so ffmpeg applies the RPU metadata and
  /// the colors come out right.
  final bool doviSoftwareDecode;
  final bool startFullscreen;
  final bool hideShellDuringPlayback;
  final String preferredAudioLanguage;
  final String preferredSubtitleLanguage;
  final bool secondarySubtitles;
  final String preferredSecondarySubtitleLanguage;
  final String preferredVersions;
  final IntroSkipMode introSkipMode;

  /// Legacy view of [introSkipMode] kept for older player builds.
  bool get skipIntro => introSkipMode == IntroSkipMode.autoSkip;
  final int seekForwardSeconds;
  final int seekBackwardSeconds;
  final double holdSpeed;
  final int cacheMegabytes;
  final int cacheSeconds;

  /// Spill the demuxer cache to disk (mpv `cache-on-disk`). The cached
  /// packets are written into [diskCacheDirectory] (mpv
  /// `demuxer-cache-dir`), which the shell can clear.
  final bool diskCacheEnabled;

  /// Maximum size of the on-disk cache in MiB (mpv `demuxer-max-bytes`).
  final int diskCacheMegabytes;

  /// Play a `.strm` item through the direct URL the server exposes
  /// (`DirectStreamUrl`) instead of letting the server proxy it
  /// (reference: strm直链播放).
  final bool strmDirectLinkPlay;

  /// Play a live-TV channel through its direct stream URL instead of the
  /// server's channel stream endpoint (reference: 电视直播直链播放).
  final bool tvChannelDirectLinkPlay;

  final bool forceStereo;
  final bool stretchImageSubtitles;

  /// Write an mpv debug log (`log-file`) per playback into the logs folder.
  final bool mpvLogEnabled;
  final int subtitleFontSize;
  final int subtitleBorderSize;
  final SubtitleStyle subtitleStyle;

  /// Last volume set inside the player (0–150).
  final int volume;
  final PlayerWindowGeometry windowGeometry;
  final String extraMpvOptions;

  /// Credentials for the player's online subtitle search (reference:
  /// OnlineSubtitleManager — OpenSubtitles REST `Api-Key`, ASSRT `token`).
  /// Per-user keys: empty means the provider is unavailable in the player.
  final String openSubtitlesApiKey;
  final String assrtToken;

  PlayerPreferences copyWith({
    HardwareDecodeMode? hardwareDecode,
    RendererPreset? rendererPreset,
    DisplayPriority? displayPriority,
    HdrPassthrough? hdrPassthrough,
    bool? doviSoftwareDecode,
    bool? startFullscreen,
    bool? hideShellDuringPlayback,
    String? preferredAudioLanguage,
    String? preferredSubtitleLanguage,
    bool? secondarySubtitles,
    String? preferredSecondarySubtitleLanguage,
    String? preferredVersions,
    IntroSkipMode? introSkipMode,
    int? seekForwardSeconds,
    int? seekBackwardSeconds,
    double? holdSpeed,
    int? cacheMegabytes,
    int? cacheSeconds,
    bool? diskCacheEnabled,
    int? diskCacheMegabytes,
    bool? strmDirectLinkPlay,
    bool? tvChannelDirectLinkPlay,
    bool? forceStereo,
    bool? stretchImageSubtitles,
    bool? mpvLogEnabled,
    int? subtitleFontSize,
    int? subtitleBorderSize,
    SubtitleStyle? subtitleStyle,
    int? volume,
    PlayerWindowGeometry? windowGeometry,
    String? extraMpvOptions,
    String? openSubtitlesApiKey,
    String? assrtToken,
  }) =>
      PlayerPreferences(
        hardwareDecode: hardwareDecode ?? this.hardwareDecode,
        rendererPreset: rendererPreset ?? this.rendererPreset,
        displayPriority: displayPriority ?? this.displayPriority,
        hdrPassthrough: hdrPassthrough ?? this.hdrPassthrough,
        doviSoftwareDecode: doviSoftwareDecode ?? this.doviSoftwareDecode,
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
        introSkipMode: introSkipMode ?? this.introSkipMode,
        seekForwardSeconds: seekForwardSeconds ?? this.seekForwardSeconds,
        seekBackwardSeconds: seekBackwardSeconds ?? this.seekBackwardSeconds,
        holdSpeed: holdSpeed ?? this.holdSpeed,
        cacheMegabytes: cacheMegabytes ?? this.cacheMegabytes,
        cacheSeconds: cacheSeconds ?? this.cacheSeconds,
        diskCacheEnabled: diskCacheEnabled ?? this.diskCacheEnabled,
        diskCacheMegabytes: diskCacheMegabytes ?? this.diskCacheMegabytes,
        strmDirectLinkPlay: strmDirectLinkPlay ?? this.strmDirectLinkPlay,
        tvChannelDirectLinkPlay:
            tvChannelDirectLinkPlay ?? this.tvChannelDirectLinkPlay,
        forceStereo: forceStereo ?? this.forceStereo,
        stretchImageSubtitles:
            stretchImageSubtitles ?? this.stretchImageSubtitles,
        mpvLogEnabled: mpvLogEnabled ?? this.mpvLogEnabled,
        subtitleFontSize: subtitleFontSize ?? this.subtitleFontSize,
        subtitleBorderSize: subtitleBorderSize ?? this.subtitleBorderSize,
        subtitleStyle: subtitleStyle ?? this.subtitleStyle,
        volume: volume ?? this.volume,
        windowGeometry: windowGeometry ?? this.windowGeometry,
        extraMpvOptions: extraMpvOptions ?? this.extraMpvOptions,
        openSubtitlesApiKey: openSubtitlesApiKey ?? this.openSubtitlesApiKey,
        assrtToken: assrtToken ?? this.assrtToken,
      );

  /// Apply keys the player reported in a `settings-changed` event (only the
  /// subtitle appearance keys are accepted).
  PlayerPreferences mergePlayerJson(Map<String, dynamic> json) => copyWith(
        subtitleFontSize:
            (json['subtitleFontSize'] as num?)?.toInt().clamp(20, 100),
        subtitleBorderSize:
            (json['subtitleBorderSize'] as num?)?.toInt().clamp(0, 12),
        volume: (json['volume'] as num?)?.toInt().clamp(0, 300),
        subtitleStyle: subtitleStyle.mergePlayerJson(json),
      );

  Map<String, dynamic> toJson() => {
        'hardwareDecode': hardwareDecode.name,
        'rendererPreset': rendererPreset.name,
        'displayPriority': displayPriority.name,
        'hdrPassthrough': hdrPassthrough.name,
        'doviSoftwareDecode': doviSoftwareDecode,
        'startFullscreen': startFullscreen,
        'hideShellDuringPlayback': hideShellDuringPlayback,
        'preferredAudioLanguage': preferredAudioLanguage,
        'preferredSubtitleLanguage': preferredSubtitleLanguage,
        'secondarySubtitles': secondarySubtitles,
        'preferredSecondarySubtitleLanguage':
            preferredSecondarySubtitleLanguage,
        'preferredVersions': preferredVersions,
        'introSkipMode': introSkipMode.name,
        'seekForwardSeconds': seekForwardSeconds,
        'seekBackwardSeconds': seekBackwardSeconds,
        'holdSpeed': holdSpeed,
        'cacheMegabytes': cacheMegabytes,
        'cacheSeconds': cacheSeconds,
        'diskCacheEnabled': diskCacheEnabled,
        'diskCacheMegabytes': diskCacheMegabytes,
        'strmDirectLinkPlay': strmDirectLinkPlay,
        'tvChannelDirectLinkPlay': tvChannelDirectLinkPlay,
        'forceStereo': forceStereo,
        'stretchImageSubtitles': stretchImageSubtitles,
        'mpvLogEnabled': mpvLogEnabled,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBorderSize': subtitleBorderSize,
        'subtitleStyle': subtitleStyle.toJson(),
        'volume': volume,
        'windowGeometry': windowGeometry.toJson(),
        'extraMpvOptions': extraMpvOptions,
        'openSubtitlesApiKey': openSubtitlesApiKey,
        'assrtToken': assrtToken,
      };

  Map<String, dynamic> toPlayerJson() => {
        'hardwareDecode': switch (hardwareDecode) {
          HardwareDecodeMode.autoSafe => 'auto-safe',
          HardwareDecodeMode.autoCopySafe => 'auto-copy-safe',
          HardwareDecodeMode.d3d11vaCopy => 'd3d11va-copy',
          HardwareDecodeMode.off => 'no',
        },
        'rendererPreset': rendererPreset.name,
        'displayPriority': switch (displayPriority) {
          DisplayPriority.auto => 'auto',
          DisplayPriority.dolbyVision => 'dovi',
          DisplayPriority.hdr => 'hdr',
          DisplayPriority.sdr => 'sdr',
        },
        'hdrPassthrough': switch (hdrPassthrough) {
          HdrPassthrough.auto => 'auto',
          HdrPassthrough.on => 'on',
          HdrPassthrough.off => 'off',
        },
        'doviSoftwareDecode': doviSoftwareDecode,
        'startFullscreen': startFullscreen,
        'preferredAudioLanguage': preferredAudioLanguage,
        'preferredSubtitleLanguage': preferredSubtitleLanguage,
        'secondarySubtitles': secondarySubtitles,
        'preferredSecondarySubtitleLanguage':
            preferredSecondarySubtitleLanguage,
        'introSkipMode': introSkipMode.name,
        'skipIntro': skipIntro,
        'seekForwardSeconds': seekForwardSeconds,
        'seekBackwardSeconds': seekBackwardSeconds,
        'holdSpeed': holdSpeed,
        'cacheMegabytes': cacheMegabytes,
        'cacheSeconds': cacheSeconds,
        'diskCacheEnabled': diskCacheEnabled,
        'diskCacheMegabytes': diskCacheMegabytes,
        'strmDirectLinkPlay': strmDirectLinkPlay,
        'tvChannelDirectLinkPlay': tvChannelDirectLinkPlay,
        'forceStereo': forceStereo,
        'stretchImageSubtitles': stretchImageSubtitles,
        'mpvLogEnabled': mpvLogEnabled,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBorderSize': subtitleBorderSize,
        ...subtitleStyle.toPlayerJson(),
        'volume': volume,
        if (windowGeometry.isValid) 'windowGeometry': windowGeometry.toJson(),
        'extraMpvOptions': parseSafeMpvOptions(extraMpvOptions),
        'onlineSubtitles': {
          'openSubtitlesApiKey': openSubtitlesApiKey,
          'assrtToken': assrtToken,
        },
      };

  factory PlayerPreferences.fromJson(Map<String, dynamic> json) =>
      PlayerPreferences(
        hardwareDecode:
            _enumValue(HardwareDecodeMode.values, json['hardwareDecode']) ??
                HardwareDecodeMode.autoSafe,
        rendererPreset:
            _enumValue(RendererPreset.values, json['rendererPreset']) ??
                RendererPreset.balanced,
        displayPriority: switch (json['displayPriority']) {
          'dovi' || 'dolbyVision' => DisplayPriority.dolbyVision,
          'hdr' => DisplayPriority.hdr,
          'sdr' => DisplayPriority.sdr,
          _ => DisplayPriority.auto,
        },
        hdrPassthrough: switch (json['hdrPassthrough']) {
          'on' || 'yes' => HdrPassthrough.on,
          'off' || 'no' => HdrPassthrough.off,
          _ => HdrPassthrough.auto,
        },
        doviSoftwareDecode: json['doviSoftwareDecode'] as bool? ?? true,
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
        introSkipMode:
            _enumValue(IntroSkipMode.values, json['introSkipMode']) ??
                // Pre-v3 boolean: true meant "auto skip".
                (json['skipIntro'] as bool? ?? false
                    ? IntroSkipMode.autoSkip
                    : IntroSkipMode.showButton),
        seekForwardSeconds: (json['seekForwardSeconds'] as num?)?.toInt() ?? 10,
        seekBackwardSeconds:
            (json['seekBackwardSeconds'] as num?)?.toInt() ?? 10,
        holdSpeed: (json['holdSpeed'] as num?)?.toDouble() ?? 2.0,
        cacheMegabytes: (json['cacheMegabytes'] as num?)?.toInt() ?? 150,
        cacheSeconds: (json['cacheSeconds'] as num?)?.toInt() ?? 30,
        diskCacheEnabled: json['diskCacheEnabled'] as bool? ?? false,
        diskCacheMegabytes: (json['diskCacheMegabytes'] as num?)?.toInt() ?? 512,
        strmDirectLinkPlay: json['strmDirectLinkPlay'] as bool? ?? false,
        tvChannelDirectLinkPlay:
            json['tvChannelDirectLinkPlay'] as bool? ?? false,
        forceStereo: json['forceStereo'] as bool? ?? false,
        stretchImageSubtitles: json['stretchImageSubtitles'] as bool? ?? false,
        mpvLogEnabled: json['mpvLogEnabled'] as bool? ?? false,
        subtitleFontSize: (json['subtitleFontSize'] as num?)?.toInt() ?? 40,
        subtitleBorderSize: (json['subtitleBorderSize'] as num?)?.toInt() ?? 2,
        subtitleStyle: json['subtitleStyle'] is Map<String, dynamic>
            ? SubtitleStyle.fromJson(
                json['subtitleStyle'] as Map<String, dynamic>)
            : const SubtitleStyle(),
        volume: (json['volume'] as num?)?.toInt() ?? 100,
        windowGeometry: json['windowGeometry'] is Map<String, dynamic>
            ? PlayerWindowGeometry.fromJson(
                json['windowGeometry'] as Map<String, dynamic>)
            : const PlayerWindowGeometry(),
        extraMpvOptions: json['extraMpvOptions'] as String? ?? '',
        openSubtitlesApiKey: json['openSubtitlesApiKey'] as String? ?? '',
        assrtToken: json['assrtToken'] as String? ?? '',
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
  'target-prim',
  'target-trc',
  'cache',
  'cache-secs',
  'demuxer-max-bytes',
  'demuxer-max-back-bytes',
  'cache-on-disk',
  'demuxer-cache-dir',
  'demuxer-cache-unlink-files',
  'audio-channels',
  'volume',
  'volume-max',
  'keep-open',
  'sub-auto',
  'sub-fonts-dir',
  'stretch-image-subs-to-screen',
  'sub-font-size',
  'sub-border-size',
  'sub-font',
  'sub-pos',
  'sub-shadow-offset',
  'sub-scale',
  'sub-bold',
  'sub-ass-override',
  'sub-color',
  'sub-border-color',
  'sub-shadow-color',
  'secondary-sub-pos',
  'secondary-sub-ass-override',
  'sub-delay',
  'secondary-sub-delay',
  'alang',
  'slang',
  'http-proxy',
  'tls-verify',
  'network-timeout',
  'stream-lavf-o',
  'demuxer-lavf-o',
  'user-agent',
  'stream-buffer-size',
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
  'msg-level',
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

/// Normalised entries of [AppPreferences.recommendFilter]: one rating or
/// genre per line, case-insensitive, blanks dropped.
List<String> recommendFilterEntries(String filter) => [
      for (final line in filter.split(RegExp(r'[\r\n]+')))
        if (line.trim().isNotEmpty) line.trim().toLowerCase(),
    ];

/// True when [officialRating] or any of [genres] is listed in [entries].
bool matchesRecommendFilter(
  List<String> entries, {
  String? officialRating,
  List<String> genres = const [],
}) {
  if (entries.isEmpty) return false;
  final rating = officialRating?.trim().toLowerCase();
  if (rating != null && rating.isNotEmpty && entries.contains(rating)) {
    return true;
  }
  return genres.any((genre) => entries.contains(genre.trim().toLowerCase()));
}
