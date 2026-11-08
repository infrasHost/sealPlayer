// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'SealPlayer';

  @override
  String get home => 'Home';

  @override
  String get favoriteMovies => 'Movies';

  @override
  String get favoriteSeries => 'Series';

  @override
  String get favoriteEpisodes => 'Episodes';

  @override
  String get favoriteCollections => 'Collections';

  @override
  String get favoritePeople => 'People';

  @override
  String get favoriteChannels => 'Channels';

  @override
  String get favoriteVideos => 'Videos';

  @override
  String get favorites => 'Favorites';

  @override
  String get aggregate => 'All Servers';

  @override
  String get servers => 'Servers';

  @override
  String get addServer => 'Add server';

  @override
  String get settings => 'Settings';

  @override
  String get search => 'Search';

  @override
  String get searchHint => 'Search movies, series, episodes…';

  @override
  String get libraries => 'Libraries';

  @override
  String get continueWatching => 'Continue watching';

  @override
  String get latestAdded => 'Recently added';

  @override
  String get retry => 'Retry';

  @override
  String get offline => 'Offline content';

  @override
  String get noContent => 'Nothing here yet';

  @override
  String get all => 'All';

  @override
  String get movies => 'Movies';

  @override
  String get series => 'Series';

  @override
  String get episodes => 'Episodes';

  @override
  String get videos => 'Videos';

  @override
  String get collections => 'Collections';

  @override
  String get people => 'People';

  @override
  String get play => 'Play';

  @override
  String get resume => 'Resume';

  @override
  String get enterServerAddress => 'Please enter the server address';

  @override
  String get serverAddressFormatError => 'Server address format error';

  @override
  String get backupAndRestore => 'Backup & restore';

  @override
  String get backupSettings => 'Also back up local settings';

  @override
  String get backupSettingsDescription =>
      'Include the app settings in the backup besides the servers';

  @override
  String get backup => 'Back up';

  @override
  String get backupToLocal => 'Back up to local file';

  @override
  String get backupToLocalDescription => 'Save all servers to a JSON file';

  @override
  String get restoreFromLocal => 'Restore from local file';

  @override
  String get restoreFromLocalDescription => 'Pick a backup file to restore';

  @override
  String get webDavConfig => 'WebDAV configuration';

  @override
  String get webDavConfigDescription =>
      'Set the WebDAV server address, account and file path';

  @override
  String get webDavFilePath => 'File path';

  @override
  String get enterWebDavFilePath => 'Please enter the file path';

  @override
  String get backupToWebDav => 'Back up to WebDAV';

  @override
  String get backupToWebDavDescription => 'Upload the backup file to WebDAV';

  @override
  String get backupToWebDavWarning =>
      'A backup at the same file path will be overwritten';

  @override
  String get restoreFromWebDav => 'Restore from WebDAV';

  @override
  String get restoreFromWebDavDescription =>
      'Download the backup file from WebDAV and restore it';

  @override
  String get backupPrivacyNote =>
      'Backup files are not encrypted and contain all server access tokens and credentials (WebDAV password, subtitle and Trakt credentials). Do not share them.';

  @override
  String get webDavHttpsRequired => 'WebDAV address must use HTTPS';

  @override
  String get traktReauthRequired =>
      'Trakt sign-in expired, please sign in again';

  @override
  String get restoreWarning =>
      'Restoring will overwrite the servers currently configured';

  @override
  String get backupSuccess => 'Backup successful';

  @override
  String get backupFailed => 'Backup failed';

  @override
  String get restoreSuccess => 'Restore successful';

  @override
  String get restoreFailed => 'Restore failed';

  @override
  String get onlineSubtitles => 'Online subtitles';

  @override
  String get onlineSubtitlesDescription =>
      'The player can search and download subtitles from OpenSubtitles and ASSRT. Both need your own credentials: a free API key from opensubtitles.com (Consumers) and the token from your assrt.net user panel.';

  @override
  String get openSubtitlesApiKey => 'OpenSubtitles API Key';

  @override
  String get openSubtitlesApiKeyDescription =>
      'Sent as the Api-Key header; anonymous accounts get 5 downloads a day';

  @override
  String get assrtToken => 'ASSRT Token';

  @override
  String get assrtTokenDescription =>
      '32-character token from assrt.net; 20 requests per minute';

  @override
  String get externalPlayers => 'External players';

  @override
  String get enableExternalMpv => 'Enable external mpv';

  @override
  String get enableExternalMpvDescription =>
      'Shows an external mpv button on the detail page';

  @override
  String get externalMpvPath => 'External mpv location';

  @override
  String get externalMpvUseSystemProxy => 'External mpv uses the system proxy';

  @override
  String get externalMpvUseSystemProxyDescription =>
      'Applies the current system proxy when launching external mpv';

  @override
  String get externalPlayerPathDescription =>
      'Leave empty to use the executable found on PATH';

  @override
  String get externalPlayerPathHint => 'C:\\path\\to\\player.exe';

  @override
  String get selectExternalMpvPath => 'Select the external mpv executable';

  @override
  String get browse => 'Browse';

  @override
  String get playWithExternalMpv => 'Play with external mpv';

  @override
  String externalPlayerNotFound(String executable) {
    return 'External player not found: $executable. Set its location in Settings.';
  }

  @override
  String get markProgress => 'Mark watched progress';

  @override
  String get removeFromResume => 'Remove from Continue Watching';

  @override
  String get removedFromResume => 'Removed from Continue Watching';

  @override
  String get moreActions => 'More';

  @override
  String moreFrom(String name) {
    return 'More from $name';
  }

  @override
  String lastPlayedOn(String date) {
    return 'Last watched $date';
  }

  @override
  String get showLastPlayedDate => 'Show last watched date';

  @override
  String get showLastPlayedDateDescription =>
      'Show on the detail page when an item was last played';

  @override
  String get jumpToEpisode => 'Jump to episode';

  @override
  String get jumpToEpisodeHint => 'Enter the episode number';

  @override
  String get jump => 'Jump';

  @override
  String episodeNotFound(int number) {
    return 'Episode $number is not in this season';
  }

  @override
  String get markPlayed => 'Mark played';

  @override
  String get markUnplayed => 'Mark unplayed';

  @override
  String get serverAddress => 'Server address';

  @override
  String get displayName => 'Display name';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get cancel => 'Cancel';

  @override
  String get login => 'Sign in';

  @override
  String get remove => 'Remove';

  @override
  String get edit => 'Edit';

  @override
  String get reconnect => 'Sign in again';

  @override
  String get general => 'General';

  @override
  String get mediaLibrary => 'Media library';

  @override
  String get player => 'Player';

  @override
  String get interaction => 'Interaction';

  @override
  String get network => 'Network';

  @override
  String get about => 'About';

  @override
  String get language => 'Language';

  @override
  String get themeMode => 'Theme';

  @override
  String get themeModeDescription =>
      'Dark, light, or follow the system setting';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get theme => 'Theme';

  @override
  String get closeToTray => 'Minimize to tray on close';

  @override
  String get checkUpdatesOnStartup => 'Check for updates on startup';

  @override
  String get checkUpdatesOnStartupDescription =>
      'Looks up the latest GitHub release once per launch';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get checkingForUpdates => 'Checking for updates…';

  @override
  String get upToDate => 'You are on the latest version';

  @override
  String updateAvailable(String version) {
    return 'New version available: $version';
  }

  @override
  String get viewRelease => 'View release';

  @override
  String get dataCache => 'Data cache';

  @override
  String get imageCache => 'Image cache';

  @override
  String get clearCache => 'Clear cache';

  @override
  String get ignoreCertificate => 'Ignore SSL certificate errors';

  @override
  String get proxy => 'HTTP proxy';

  @override
  String get save => 'Save';

  @override
  String get loading => 'Loading…';

  @override
  String get addServerDescription =>
      'Connect an Emby server; credentials stay in secure local storage';

  @override
  String get reconnectDescription =>
      'This server needs authentication again; the password is never saved';

  @override
  String get displayNameHint => 'Leave blank to use the server name';

  @override
  String get requiredField => 'This field is required';

  @override
  String get note => 'Note';

  @override
  String get noteHint => 'Optional and stored only on this device';

  @override
  String get serverRoutes => 'Server routes';

  @override
  String get serverRoutesDescription =>
      'Extra addresses for this server. On startup the first reachable one (main address first) is used; you can switch here or inside the player.';

  @override
  String get addRoute => 'Add route';

  @override
  String get routeName => 'Name';

  @override
  String get mainRoute => 'Main address';

  @override
  String get changePassword => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get confirmPassword => 'Confirm new password';

  @override
  String get passwordMismatch => 'The new passwords do not match';

  @override
  String get passwordCurrentWrong => 'The current password is incorrect';

  @override
  String get passwordChanged => 'Password changed';

  @override
  String get privateServer => 'Private server';

  @override
  String get privateServerDescription =>
      'Hidden from the server list, aggregate views and search while private servers are hidden';

  @override
  String get showPrivateServers => 'Show private servers';

  @override
  String get hidePrivateServers => 'Hide private servers';

  @override
  String get editServer => 'Edit server';

  @override
  String get chooseIcon => 'Choose icon';

  @override
  String get removeServerTitle => 'Remove server';

  @override
  String removeServerMessage(String name) {
    return 'Remove “$name”? Its saved token and cached data will also be cleared from this device.';
  }

  @override
  String get connected => 'Connected';

  @override
  String get connecting => 'Connecting';

  @override
  String get reauthRequired => 'Sign-in required';

  @override
  String get manageServer => 'Manage server';

  @override
  String get noServers => 'No servers added';

  @override
  String get partialFailure =>
      'Some servers are unavailable; successful results are kept';

  @override
  String get staleCacheNotice =>
      'Showing offline cache; playback and changes are disabled';

  @override
  String get enterSearch => 'Type to start searching';

  @override
  String get noSearchResults => 'No matching content';

  @override
  String get serverFilter => 'Server';

  @override
  String get typeFilter => 'Type';

  @override
  String get sort => 'Sort';

  @override
  String get newest => 'Recently added';

  @override
  String get nameSort => 'Name';

  @override
  String get back => 'Back';

  @override
  String get scrollLeft => 'Scroll left';

  @override
  String get scrollRight => 'Scroll right';

  @override
  String get minimize => 'Minimize';

  @override
  String get maximize => 'Maximize';

  @override
  String get restore => 'Restore';

  @override
  String get close => 'Close';

  @override
  String get items => 'items';

  @override
  String get loadingFailed => 'Failed to load';

  @override
  String get searchAcrossServers =>
      'Search every signed-in server concurrently';

  @override
  String get settingsDescription =>
      'Only settings that are available and take effect are shown';

  @override
  String get languageAndAppearance => 'Language and appearance';

  @override
  String get languageDescription =>
      'Follow the system or choose a fixed UI language';

  @override
  String get followSystem => 'Follow system';

  @override
  String get accentColor => 'Accent color';

  @override
  String get compactDensity => 'Compact density';

  @override
  String get compactDensityDescription =>
      'Reduce spacing in controls and lists';

  @override
  String get behavior => 'Application behavior';

  @override
  String get closeToTrayDescription =>
      'Keep running in the system tray after closing the window';

  @override
  String get startupPage => 'Startup page';

  @override
  String get homeModules => 'Home modules';

  @override
  String get enabledLibraries => 'Enabled libraries';

  @override
  String get enabledLibrariesDescription =>
      'Choose which libraries appear on Home and in the library browser for each server';

  @override
  String get allLibrariesEnabled => 'All libraries enabled';

  @override
  String enabledLibraryCount(int count) {
    return '$count libraries enabled';
  }

  @override
  String get selectAtLeastOneLibrary => 'Keep at least one library enabled';

  @override
  String get showHero => 'Daily recommendations';

  @override
  String get showHeroDescription =>
      'A random pick of unplayed titles at the top of the home page, refreshed daily';

  @override
  String get recommendFilter => 'Daily recommendations filter';

  @override
  String get recommendFilterDescription =>
      'Titles matching these ratings or genres no longer appear in daily recommendations. One entry per line';

  @override
  String get posterRatings => 'Show ratings on posters';

  @override
  String get artworkAndCache => 'Artwork and cache';

  @override
  String get imageQuality => 'Image quality';

  @override
  String get low => 'Low';

  @override
  String get medium => 'Medium';

  @override
  String get high => 'High';

  @override
  String get original => 'Original';

  @override
  String get offlineCacheDescription =>
      'Allow cached browsing while a server is unavailable';

  @override
  String get cacheRetention => 'Cache retention';

  @override
  String get days => 'days';

  @override
  String get clearCacheDescription => 'Clear API data and cached artwork';

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String get playbackAndRendering => 'Playback and rendering';

  @override
  String get hardwareDecode => 'Hardware decoding';

  @override
  String get hardwareDecodeDescription =>
      'Use a safe preset with automatic fallback';

  @override
  String get renderQuality => 'Rendering quality';

  @override
  String get balanced => 'Balanced';

  @override
  String get quality => 'Quality';

  @override
  String get compatibility => 'Compatibility';

  @override
  String get displayPriority => 'Display priority';

  @override
  String get displayPriorityDescription =>
      'How HDR and Dolby Vision content is presented';

  @override
  String get displayPriorityAuto => 'Automatic';

  @override
  String get displayPriorityDolbyVision => 'Dolby Vision first';

  @override
  String get displayPriorityHdr => 'HDR first';

  @override
  String get displayPrioritySdr => 'SDR first';

  @override
  String get hdrPassthrough => 'HDR passthrough';

  @override
  String get hdrPassthroughDescription =>
      'Tags the output as HDR for the system; needs the D3D11 passthrough backend';

  @override
  String get hdrPassthroughAuto => 'Automatic';

  @override
  String get on => 'On';

  @override
  String get doviSoftwareDecode =>
      'Fix Dolby Vision colors (software decoding)';

  @override
  String get doviSoftwareDecodeDescription =>
      'Pure Dolby Vision without an HDR10 base layer prefers software decoding to fix colors; other titles keep hardware decoding. Switch HW/SW inside the player';

  @override
  String get startFullscreen => 'Start playback fullscreen';

  @override
  String get hideShellDuringPlayback => 'Hide the main window during playback';

  @override
  String get languageAndTracks => 'Languages and tracks';

  @override
  String get preferredAudioLanguage => 'Preferred audio language';

  @override
  String get primarySubtitleLanguage => 'Primary subtitle language';

  @override
  String get secondarySubtitles => 'Enable secondary subtitles';

  @override
  String get secondarySubtitleLanguage => 'Secondary subtitle language';

  @override
  String get languageCodeHint => 'Use ISO language codes such as zh, en or jpn';

  @override
  String get versionPreference => 'Media version matching';

  @override
  String get versionPreferenceDescription =>
      'Comma-separated keywords in priority order';

  @override
  String get introSkipMode => 'Skip intros and outros';

  @override
  String get introSkipModeDescription =>
      'What to do when the server marks an intro/outro, or a range was configured for a series inside the player';

  @override
  String get introSkipOff => 'Off';

  @override
  String get introSkipShowButton => 'Show a skip button';

  @override
  String get introSkipAuto => 'Auto skip (5 s countdown)';

  @override
  String get autoSkipIntro => 'Automatically skip intros';

  @override
  String get autoSkipIntroDescription =>
      'Uses Emby IntroStart / IntroEnd markers';

  @override
  String get audioSubtitleAndCache => 'Audio, subtitles and cache';

  @override
  String get cacheSize => 'Player cache size';

  @override
  String get cacheDuration => 'Player cache duration';

  @override
  String get forceStereo => 'Force stereo output';

  @override
  String get stretchImageSubtitles => 'Scale bitmap subtitles';

  @override
  String get subtitleSize => 'Subtitle size';

  @override
  String get subtitleBorder => 'Subtitle border';

  @override
  String get subtitleStyle => 'Subtitle style';

  @override
  String get subtitleStyleDescription =>
      'Changes made inside the player are synced back here';

  @override
  String get subtitleFont => 'Subtitle font';

  @override
  String get subtitleFontHint =>
      'Leave empty for the mpv default; use an installed or imported family name such as Microsoft YaHei';

  @override
  String get importedFonts => 'Imported fonts';

  @override
  String get importedFontsDescription =>
      'Add TTF / OTF files; the player also offers them in its subtitle font picker';

  @override
  String importedFontsCount(int count) {
    return '$count font file(s) imported';
  }

  @override
  String get importFont => 'Import font';

  @override
  String get subtitlePosition => 'Subtitle position';

  @override
  String get subtitleShadowOffset => 'Subtitle shadow';

  @override
  String get subtitleScale => 'Subtitle scale';

  @override
  String get subtitleBold => 'Bold subtitles';

  @override
  String get subtitleAssOverride => 'Override ASS/SSA styles';

  @override
  String get subtitleAssOverrideDescription =>
      'Whether the settings above replace the styling embedded in ASS subtitles';

  @override
  String get assOverrideNo => 'No';

  @override
  String get assOverrideYes => 'Yes';

  @override
  String get assOverrideScale => 'Scale only';

  @override
  String get assOverrideForce => 'Force';

  @override
  String get assOverrideStrip => 'Strip';

  @override
  String get subtitleColor => 'Subtitle colour';

  @override
  String get subtitleBorderColor => 'Border colour';

  @override
  String get subtitleShadowColor => 'Shadow colour';

  @override
  String get colorHint => '#AARRGGBB';

  @override
  String get secondarySubtitlePosition => 'Secondary subtitle position';

  @override
  String get secondarySubtitleAssOverride =>
      'Secondary subtitle ASS/SSA override';

  @override
  String get advanced => 'Advanced';

  @override
  String get customMpvConfig => 'Custom mpv.conf';

  @override
  String get customMpvConfigDescription =>
      'The whole file is injected into mpv; the shell\'s structured options (decoding, rendering, subtitles, cache, proxy) still win';

  @override
  String get openInEditor => 'Open in editor';

  @override
  String get mpvConfigSaved => 'mpv.conf saved';

  @override
  String get customMpvOptions => 'Custom mpv options';

  @override
  String get customMpvOptionsDescription =>
      'One key=value per line; rendering, authentication, scripts and event protocol options are blocked';

  @override
  String acceptedOptions(int count) {
    return '$count safe options will be applied';
  }

  @override
  String get seekControls => 'Seeking and hold actions';

  @override
  String get seekForward => 'Seek forward';

  @override
  String get seekBackward => 'Seek backward';

  @override
  String get holdSpeed => 'Hold-to-speed-up rate';

  @override
  String get holdSpeedDescription =>
      'Hold → or the right mouse button; returns to normal speed when released';

  @override
  String get httpProxy => 'HTTP proxy';

  @override
  String get httpProxyDescription =>
      'Leave blank for a direct connection; only HTTP proxies are supported';

  @override
  String get security => 'Security';

  @override
  String get ignoreCertificateWarning =>
      'Applies to both API requests and subsequently launched mpv processes';

  @override
  String get securityWarning => 'Security warning';

  @override
  String get ignoreCertificateConfirm =>
      'Ignoring certificate errors can expose account tokens. Only use this on a network you fully trust. Continue?';

  @override
  String get continueAction => 'Continue';

  @override
  String get invalidHttpProxy => 'Enter a valid HTTP proxy URL';

  @override
  String get logs => 'Logs';

  @override
  String get logDirectory => 'Log directory';

  @override
  String get openFolder => 'Open folder';

  @override
  String get playerLogEnabled => 'Player log';

  @override
  String get playerLogEnabledDescription =>
      'Write an mpv debug log for every playback into the log directory';

  @override
  String get playerLogPrivacyNote =>
      'Player logs contain stream URLs and your access token. Share them with care.';

  @override
  String get diagnosticLogNote =>
      'Every playback writes a compact diagnostic log with load and failure details; access tokens are removed automatically.';

  @override
  String get playbackFailedHint =>
      'The failure reason was written to the diagnostic log. Open Settings → Logs to view it.';

  @override
  String get aboutDescription =>
      'A multi-server Emby client for Windows with a Flutter desktop shell and a native Qt / libmpv player.';

  @override
  String get details => 'Details';

  @override
  String get noLibraries => 'No media libraries are available';

  @override
  String get selectLibrary => 'Select library';

  @override
  String get genres => 'Genres';

  @override
  String get tags => 'Tags';

  @override
  String get folders => 'Folders';

  @override
  String get rating => 'Rating';

  @override
  String get filter => 'Filter';

  @override
  String get playbackStatus => 'Playback status';

  @override
  String get any => 'Any';

  @override
  String get notPlayed => 'Unplayed';

  @override
  String get mediaType => 'Media type';

  @override
  String get year => 'Year';

  @override
  String get studioFilter => 'Studio';

  @override
  String get officialRating => 'Official rating';

  @override
  String get dateAdded => 'Date added';

  @override
  String get titleSort => 'Title';

  @override
  String get imdbRating => 'IMDb rating';

  @override
  String get criticRating => 'Critic rating';

  @override
  String get productionYear => 'Production year';

  @override
  String get premiereDate => 'Premiere date';

  @override
  String get datePlayed => 'Date played';

  @override
  String get playbackDuration => 'Runtime';

  @override
  String get gridDensity => 'Grid density';

  @override
  String get backToCategories => 'Back to categories';

  @override
  String get overview => 'Overview';

  @override
  String get cast => 'Cast and crew';

  @override
  String get favorite => 'Favorite';

  @override
  String get unfavorite => 'Remove favorite';

  @override
  String get played => 'Played';

  @override
  String get unplayed => 'Mark unplayed';

  @override
  String get versions => 'Media versions';

  @override
  String get audioTrack => 'Audio track';

  @override
  String get subtitleTrack => 'Primary subtitle';

  @override
  String get secondarySubtitle => 'Secondary subtitle';

  @override
  String get chapters => 'Chapters';

  @override
  String get similar => 'Similar';

  @override
  String get studios => 'Studios';

  @override
  String get externalLinks => 'External links';

  @override
  String get mediaInfo => 'Media information';

  @override
  String get selectVersion => 'Select version';

  @override
  String get selectTrack => 'Select track';

  @override
  String get noPlayback => 'No playable version available';

  @override
  String get offlineWrites =>
      'Favorites and watched state cannot change while offline';

  @override
  String get chapterPlay => 'Play from here';

  @override
  String get bitrate => 'Bitrate';

  @override
  String get fileSize => 'File size';

  @override
  String get resolution => 'Resolution';

  @override
  String get sourceName => 'Version name';

  @override
  String get refreshDetails => 'Refresh details';

  @override
  String get off => 'Off';

  @override
  String get seriesOverview => 'Series overview';

  @override
  String get seasons => 'Seasons';

  @override
  String seasonCount(int count) {
    return '$count seasons';
  }

  @override
  String get backToOverview => 'Back to series overview';

  @override
  String get continueSeries => 'Continue watching';

  @override
  String get noEpisodes => 'No episodes in this season';

  @override
  String episodeCount(int count) {
    return '$count episodes';
  }

  @override
  String runtimeHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String runtimeMinutes(int minutes) {
    return '${minutes}m';
  }

  @override
  String runtimeSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String get trakt => 'Trakt';

  @override
  String get traktSync => 'Trakt sync';

  @override
  String get traktSyncDescription => 'Mirror the watched state to Trakt';

  @override
  String get traktClientId => 'Client ID';

  @override
  String get traktCredentialsDescription =>
      'Credentials of the app created at trakt.tv/oauth/applications';

  @override
  String get traktWatchedThreshold => 'Watched threshold';

  @override
  String get traktWatchedThresholdDescription =>
      'An item counts as watched above this percentage';

  @override
  String traktSignedInAs(String username) {
    return 'Signed in as $username';
  }

  @override
  String get traktNotSignedIn => 'Not signed in';

  @override
  String get traktSignIn => 'Sign in to Trakt';

  @override
  String get traktSignOut => 'Sign out of Trakt';

  @override
  String get traktSignOutConfirm => 'Sign out of Trakt?';

  @override
  String get traktLoginTitle => 'Sign in to Trakt';

  @override
  String traktLoginInstructions(String url, String code) {
    return 'Open $url in a browser and enter the code $code';
  }

  @override
  String get traktOpenBrowser => 'Open the Trakt authorization page';

  @override
  String get traktWaitingForApproval => 'Waiting for approval…';

  @override
  String get traktLoginFailed => 'Trakt sign-in failed';

  @override
  String get traktLoginExpired => 'The code expired, please try again';

  @override
  String get traktLoginDenied => 'Authorization was declined';

  @override
  String get traktSignedIn => 'Signed in to Trakt';

  @override
  String get traktSignedOut => 'Signed out of Trakt';

  @override
  String get traktNeedsCredentials => 'Fill in the client ID first';

  @override
  String get traktSyncNotEnabled => 'Trakt sync is off';

  @override
  String get directLinkPlayback => 'Direct link playback';

  @override
  String get diskCache => 'Store cached video on disk';

  @override
  String get diskCacheDescription =>
      'Write the buffered data to a disk folder instead of memory, trading disk space for fewer re-buffers';

  @override
  String get maxDiskCacheSize => 'Maximum disk cache size';

  @override
  String get clearDiskCache => 'Clear disk cache';

  @override
  String get diskCacheCleared => 'Disk cache cleared';

  @override
  String get clearDiskCacheDescription =>
      'Delete the cached files in the disk cache folder';

  @override
  String get strmDirectLinkPlay => 'strm direct link playback';

  @override
  String get strmDirectLinkPlayDescription =>
      'Play a .strm item through its direct URL when the server exposes one. Some servers are incompatible — only enable it when you need it';

  @override
  String get tvChannelDirectLinkPlay => 'Live TV direct link playback';

  @override
  String get tvChannelDirectLinkPlayDescription =>
      'Play live TV channels through their direct stream URL';

  @override
  String get useHttp2 => 'Use the HTTP/2 protocol';

  @override
  String get useHttp2Description =>
      'The player talks to the server over HTTP/2 (the media stream itself is still fetched by mpv over HTTP/1.1)';

  @override
  String get liveTv => 'Live TV';

  @override
  String get liveTvChannel => 'Live channel';

  @override
  String get sortServers => 'Reorder servers';

  @override
  String get sortServersHint =>
      'Drag the handle to reorder; changes save immediately';

  @override
  String chapterNumber(int number) {
    return 'Chapter $number';
  }

  @override
  String get viewAll => 'View all';

  @override
  String get viewMore => 'More';

  @override
  String get errorTitle => 'Something went wrong';

  @override
  String get errorGeneric => 'Couldn\'t load this content. Please try again.';

  @override
  String get errorDetails => 'Technical details';

  @override
  String get emptyAddServer => 'Add a server';

  @override
  String get emptyClearFilters => 'Clear filters';

  @override
  String get nowPlaying => 'Now playing';

  @override
  String get selectedItem => 'Selected';

  @override
  String get settingsSearchHint => 'Search settings…';

  @override
  String get settingsGroupPlayback => 'Playback & rendering';

  @override
  String get settingsGroupSubtitles => 'Subtitles & danmaku';

  @override
  String get settingsGroupAdvanced => 'Advanced';

  @override
  String get settingsGroupGeneral => 'General';

  @override
  String get showAllSettings => 'Show all';

  @override
  String get collapseSection => 'Collapse';

  @override
  String get expandSection => 'Expand';

  @override
  String get shortcutSearch => 'Search';

  @override
  String get shortcutRefresh => 'Refresh';

  @override
  String get shortcutPlayPause => 'Play or pause';

  @override
  String get shortcutToggleSidebar => 'Toggle sidebar';

  @override
  String get shortcutsTitle => 'Keyboard shortcuts';

  @override
  String get loginFailed => 'Sign-in failed';

  @override
  String get connectToServer => 'Connect to your Emby server';

  @override
  String get enterValidServerAddress => 'Enter a valid server address';

  @override
  String get enterUsername => 'Please enter your username';

  @override
  String get recentlyUsed => 'Recently used';

  @override
  String get connectAction => 'Connect';

  @override
  String get confirmClearTitle => 'Clear this show\'s settings?';

  @override
  String get confirmClearBody => 'This can\'t be undone.';

  @override
  String get confirmAction => 'Confirm';

  @override
  String get undo => 'Undo';

  @override
  String get aboutFontCredit =>
      'This app uses the MiSans variable font. © Xiaomi Inc. All rights reserved. Font files are unmodified.';

  @override
  String get aboutFontLicenseLink => 'MiSans Font IP License (official site)';
}
