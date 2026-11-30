// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Seal Player';

  @override
  String get navHome => 'Home';

  @override
  String get navLibrary => 'Library';

  @override
  String get navFavorites => 'Favorites';

  @override
  String get navSearch => 'Search';

  @override
  String get navServers => 'Servers';

  @override
  String get navSettings => 'Settings';

  @override
  String get navDebugPlayer => 'Player debug';

  @override
  String get navCollapsePane => 'Collapse navigation';

  @override
  String get navExpandPane => 'Expand navigation';

  @override
  String get navOpenPane => 'Open navigation';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'Follow system';

  @override
  String get seeAll => 'See all';

  @override
  String get back => 'Back';

  @override
  String get retry => 'Retry';

  @override
  String get cancel => 'Cancel';

  @override
  String get switchRoute => 'Switch route';

  @override
  String get errorUnauthorized =>
      'Your sign-in has expired. Remove this server on the Servers page, then sign in again.';

  @override
  String get errorUnreachable =>
      'Can\'t reach the server. Check your network, or switch to another route.';

  @override
  String get errorCertificate =>
      'The server\'s certificate isn\'t trusted. If this is your own server, with a self-signed certificate for example, turn on “Ignore certificate errors from Emby servers” under Settings › Network.';

  @override
  String errorServer(int code) {
    return 'The server returned an error ($code). Try again later.';
  }

  @override
  String get emptyList => 'Nothing here yet';

  @override
  String get sortName => 'By name';

  @override
  String get sortDateAdded => 'By date added';

  @override
  String get sortReleaseDate => 'By release date';

  @override
  String get sortRating => 'By rating';

  @override
  String get sortAscending => 'Ascending. Click for descending.';

  @override
  String get sortDescending => 'Descending. Click for ascending.';

  @override
  String get filterAllPlayStates => 'All';

  @override
  String get filterUnplayed => 'Unwatched';

  @override
  String get filterPlayed => 'Watched';

  @override
  String get filterAllGenres => 'All genres';

  @override
  String get filterAllYears => 'All years';

  @override
  String get continueWatching => 'Continue watching';

  @override
  String latestIn(String library) {
    return 'Latest · $library';
  }

  @override
  String get resume => 'Resume';

  @override
  String get rowScrollBack => 'Previous page';

  @override
  String get rowScrollForward => 'Next page';

  @override
  String get play => 'Play';

  @override
  String get details => 'Details';

  @override
  String get kindMovies => 'Movies';

  @override
  String get kindSeries => 'Series';

  @override
  String get kindEpisodes => 'Episodes';

  @override
  String get kindCollections => 'Collections';

  @override
  String get kindPeople => 'Cast and crew';

  @override
  String get searchHint => 'Search movies, series, people';

  @override
  String get searchPrompt => 'Type a title or a name to search';

  @override
  String searchEmpty(String term) {
    return 'Nothing found for “$term”';
  }

  @override
  String get favoritesEmpty =>
      'No favorites yet. Use the heart button on a detail page to add one.';

  @override
  String get loginSubtitle => 'Sign in to your Emby server';

  @override
  String get loginServerUrl => 'Server address';

  @override
  String get loginUsername => 'Username';

  @override
  String get loginPassword => 'Password';

  @override
  String get loginAction => 'Sign in';

  @override
  String get loginFailed => 'Sign-in failed';

  @override
  String get loginWrongCredentials => 'Wrong username or password.';

  @override
  String get loginCertificate =>
      'The server\'s certificate isn\'t trusted. If this is your own server, with a self-signed certificate for example, you can ignore certificate errors and sign in.';

  @override
  String get loginIgnoreCertificate => 'Ignore and sign in';

  @override
  String get serverAdd => 'Add server';

  @override
  String get serverRemove => 'Remove';

  @override
  String serverRemoveTitle(String name) {
    return 'Remove “$name”?';
  }

  @override
  String get serverRemoveBody =>
      'This deletes the sign-in and routes saved on this PC. Watch history on the server is not affected.';

  @override
  String get serverCurrent => 'In use';

  @override
  String get serverUse => 'Switch to this server';

  @override
  String get serverRoutes => 'Routes';

  @override
  String get routeAdd => 'Add route';

  @override
  String get routeRemove => 'Delete route';

  @override
  String get routeName => 'Route name';

  @override
  String get routeNameHint => 'For example: LAN, reverse proxy';

  @override
  String get routeCheckFailed => 'This route doesn\'t work';

  @override
  String get sectionMediaInfo => 'Media info';

  @override
  String get sectionCast => 'Cast and crew';

  @override
  String get sectionSimilar => 'More like this';

  @override
  String get favoriteAdd => 'Add to favorites';

  @override
  String get favoriteRemove => 'Remove from favorites';

  @override
  String get markPlayed => 'Mark as watched';

  @override
  String get markUnplayed => 'Mark as unwatched';

  @override
  String get mediaFile => 'File';

  @override
  String get mediaVideo => 'Video';

  @override
  String get mediaAudio => 'Audio';

  @override
  String get mediaSubtitles => 'Subtitles';

  @override
  String durationHm(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String durationM(int minutes) {
    return '$minutes min';
  }

  @override
  String get playFromStart => 'Play from start';

  @override
  String get playerPause => 'Pause';

  @override
  String get playerPreviousEpisode => 'Previous episode';

  @override
  String get playerNextEpisode => 'Next episode';

  @override
  String get playerMute => 'Mute';

  @override
  String get playerUnmute => 'Unmute';

  @override
  String playerVolume(int value) {
    return 'Volume $value';
  }

  @override
  String get playerSubtitleOff => 'Off';

  @override
  String get playerSecondSubtitle => 'Second subtitle';

  @override
  String get playerChapters => 'Chapters';

  @override
  String get playerVersion => 'Version';

  @override
  String get playerSpeed => 'Speed';

  @override
  String get playerSoftwareDecoding => 'Software decoding';

  @override
  String playerNow(String decoder) {
    return 'now $decoder';
  }

  @override
  String get playerScreenshot => 'Screenshot';

  @override
  String playerScreenshotSaved(String path) {
    return 'Screenshot saved to $path';
  }

  @override
  String get playerScreenshotFailed =>
      'Screenshot failed. Check the screenshot folder in Settings.';

  @override
  String get playerFullscreen => 'Full screen';

  @override
  String get playerExitFullscreen => 'Exit full screen';

  @override
  String playerReconnecting(int attempt, int total) {
    return 'Reconnecting ($attempt/$total)';
  }

  @override
  String get playerSlow =>
      'Loading is slow. Go back and switch routes on the Servers page.';

  @override
  String playerNextIn(int seconds) {
    return 'Next episode in $seconds s';
  }

  @override
  String get playerPlayNow => 'Play now';

  @override
  String get settingsScreenshots => 'Screenshots';

  @override
  String get settingsScreenshotDir => 'Folder';

  @override
  String get settingsScreenshotFormat => 'Format';

  @override
  String get settingsScreenshotSubtitles => 'Include subtitles in screenshots';

  @override
  String get close => 'Close';

  @override
  String get playerSkipIntro => 'Skip intro';

  @override
  String get playerSkipCredits => 'Skip credits';

  @override
  String get playerRoute => 'Route';

  @override
  String get onlineSubTitle => 'Search subtitles online';

  @override
  String get onlineSubNeedsKey =>
      'No key for this source yet. Add it in Settings > Subtitles and danmaku.';

  @override
  String get onlineSubFailed =>
      'The request failed. Check your network and the key, then try again.';

  @override
  String get onlineSubNone => 'No subtitles found. Try other keywords.';

  @override
  String get onlineSubEmpty => 'This result has no usable subtitle file.';

  @override
  String onlineSubArchive(String format) {
    return '$format archives are not supported. Choose another result.';
  }

  @override
  String get onlineSubPickFile => 'Choose the subtitle file to load';

  @override
  String onlineSubDownloads(int count) {
    return '$count downloads';
  }

  @override
  String get subStyleTitle => 'Subtitle style';

  @override
  String get subStyleAssNote =>
      'These apply to plain-text subtitles such as SRT. ASS subtitles keep their own styling.';

  @override
  String get subStyleDelay => 'Subtitle delay';

  @override
  String get subStyleFontSize => 'Font size';

  @override
  String get subStyleScale => 'Scale';

  @override
  String get subStylePosition => 'Position';

  @override
  String get subStyleSecondPosition => 'Second subtitle position';

  @override
  String get subStyleFont => 'Font';

  @override
  String get subStyleFontHint => 'Font name; empty for the default';

  @override
  String get subStyleBold => 'Bold';

  @override
  String get subStyleColor => 'Text color';

  @override
  String get subStyleBorder => 'Outline width';

  @override
  String get subStyleBorderColor => 'Outline color';

  @override
  String get subStyleShadow => 'Shadow';

  @override
  String get subStyleShadowColor => 'Shadow color';

  @override
  String get danmaku => 'Danmaku';

  @override
  String get danmakuShow => 'Show danmaku';

  @override
  String get danmakuOff => 'Danmaku is off.';

  @override
  String get danmakuNeedsCredentials =>
      'No dandanplay AppId and AppSecret yet. Add them in Settings > Subtitles and danmaku.';

  @override
  String get danmakuLoading => 'Loading danmaku…';

  @override
  String danmakuLoaded(String title, int count) {
    return '$title · $count comments';
  }

  @override
  String get danmakuNotFound => 'No matching anime or episode found.';

  @override
  String get danmakuFailed =>
      'Could not load danmaku. Check your network and the keys.';

  @override
  String get danmakuChangeMatch => 'Match another anime';

  @override
  String get danmakuOpacity => 'Opacity';

  @override
  String get danmakuSize => 'Font size';

  @override
  String get danmakuSpeed => 'Scroll speed';

  @override
  String get danmakuArea => 'Display area';

  @override
  String get danmakuMax => 'Most on screen at once';

  @override
  String get danmakuOffset => 'Time offset';

  @override
  String get danmakuOutline => 'Outline';

  @override
  String get danmakuBlock => 'Block';

  @override
  String get danmakuBlockScroll => 'Scrolling comments';

  @override
  String get danmakuBlockTop => 'Top comments';

  @override
  String get danmakuBlockBottom => 'Bottom comments';

  @override
  String get danmakuBlockColored => 'Colored comments';

  @override
  String get danmakuKeywords => 'Blocked keywords';

  @override
  String get danmakuKeywordsHint => 'Separate with commas or new lines';

  @override
  String get settingsPlayback => 'Playback';

  @override
  String get settingsAudioDevice => 'Audio output device';

  @override
  String get settingsAudioDeviceAuto => 'Automatic';

  @override
  String get settingsPassthrough => 'Audio passthrough';

  @override
  String get settingsPassthroughHint =>
      'Sends AC3, E-AC3, DTS, DTS-HD and TrueHD untouched to a receiver. Leave off without a receiver or soundbar.';

  @override
  String get settingsExclusive => 'Exclusive mode';

  @override
  String get settingsExclusiveHint =>
      'Takes the audio device for itself while playing; other apps are silent.';

  @override
  String get settingsFonts => 'Subtitle fonts';

  @override
  String settingsFontsHint(int count) {
    return 'Put .ttf, .otf or .ttc files in this folder; they are used from the next playback. $count files now.';
  }

  @override
  String get settingsOpenFolder => 'Open folder';

  @override
  String get settingsMpvConf => 'Custom mpv options';

  @override
  String get settingsMpvConfHint =>
      'One name=value per line, as in mpv.conf. Used from the next playback.';

  @override
  String settingsMpvConfIgnored(String names) {
    return 'These options are controlled by the app and were ignored: $names';
  }

  @override
  String get settingsOnlineSub => 'Online subtitles';

  @override
  String get settingsOpenSubtitlesKey => 'OpenSubtitles API key';

  @override
  String get settingsAssrtToken => 'ASSRT token';

  @override
  String get settingsDanmaku => 'Danmaku';

  @override
  String get settingsDandanAppId => 'dandanplay AppId';

  @override
  String get settingsDandanAppSecret => 'dandanplay AppSecret';

  @override
  String get settingsSecretsHint =>
      'Keys are encrypted with Windows DPAPI in a separate file, not in the settings file.';

  @override
  String get subStyleReset => 'Reset to defaults';

  @override
  String get trayShow => 'Show Seal Player';

  @override
  String get trayQuit => 'Quit';

  @override
  String get closeAskTitle => 'What should closing the window do?';

  @override
  String get closeAskBody =>
      'In the tray, Seal Player keeps running in the background. Click its tray icon to bring it back. You can change this later in Settings > General.';

  @override
  String get closeToTray => 'Minimize to tray';

  @override
  String get closeExit => 'Quit the app';

  @override
  String get closeActionAsk => 'Ask every time';

  @override
  String get settingsCloseAction => 'When closing the window';

  @override
  String get settingsCloseActionHint =>
      'Minimizing to the tray stops the video first and saves your position. The tray icon is shown only while \"Minimize to tray\" is selected.';

  @override
  String get liveNow => 'Live';

  @override
  String get livePreviousChannel => 'Previous channel';

  @override
  String get liveNextChannel => 'Next channel';

  @override
  String get liveChannels => 'Channels';

  @override
  String get liveEmpty => 'This server has no live TV channels.';

  @override
  String get settingsLive => 'Live TV';

  @override
  String get settingsLiveDirect => 'Play live channels from their own address';

  @override
  String get settingsLiveDirectHint =>
      'When a channel has its own stream address (an IPTV source), the player connects to it directly instead of going through the Emby server. Turn this off if channels fail to play.';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsSubtitlesDanmaku => 'Subtitles and danmaku';

  @override
  String get settingsNetwork => 'Network';

  @override
  String get settingsTrakt => 'Trakt';

  @override
  String get settingsBackup => 'Backup and restore';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsAudio => 'Audio';

  @override
  String get settingsBrowse => 'Browse…';

  @override
  String get settingsProxy => 'Proxy';

  @override
  String get proxyDirect => 'No proxy';

  @override
  String get proxySystem => 'Use the system proxy';

  @override
  String get proxyManual => 'Set manually';

  @override
  String get proxySystemNone =>
      'No proxy is switched on in Windows right now, so the app connects directly.';

  @override
  String proxySystemFound(String server) {
    return 'Proxy set in Windows: $server';
  }

  @override
  String get proxyAddress => 'Proxy address';

  @override
  String get proxyAddressInvalid =>
      'This is not a proxy address. Write host:port, for example 127.0.0.1:7890.';

  @override
  String get proxyEmby => 'Use the proxy for Emby servers';

  @override
  String get proxyEmbyHint => 'Covers the API, images and video.';

  @override
  String get proxyOthers => 'Use the proxy for other services';

  @override
  String get proxyOthersHint =>
      'Trakt, OpenSubtitles, ASSRT, dandanplay and WebDAV.';

  @override
  String get proxyHint =>
      'Only HTTP proxies are supported, not SOCKS. Changes apply to later requests and to the next playback.';

  @override
  String get settingsCertificates => 'Certificates';

  @override
  String get certificatesIgnore =>
      'Ignore certificate errors from Emby servers';

  @override
  String get certificatesHint =>
      'Turn this on only when your server uses a self-signed certificate.';

  @override
  String get certificatesConfirmTitle => 'Ignore certificate errors?';

  @override
  String get certificatesConfirmBody =>
      'The app will stop checking that an Emby server is who it claims to be. Someone on the network could pose as your server and capture your sign-in.';

  @override
  String get certificatesConfirm => 'Turn on anyway';

  @override
  String get traktHint =>
      'When signed in, every movie or episode you finish is added to your Trakt history. Marking an item as played on its page adds it too.';

  @override
  String get traktSignIn => 'Sign in to Trakt';

  @override
  String get traktSignOut => 'Sign out';

  @override
  String get traktSignedIn => 'Signed in to Trakt';

  @override
  String traktSignedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String traktPending(int count) {
    return '$count watched items waiting to sync';
  }

  @override
  String get traktSyncNow => 'Sync now';

  @override
  String get traktBrowserSignIn => 'Sign in with browser';

  @override
  String get traktDeviceSignIn => 'Use a device code';

  @override
  String get traktBrowserSteps =>
      'Your browser opens Trakt\'s sign-in page. Finish there, then come back to this window.';

  @override
  String get traktSignInUnavailable =>
      'The local sign-in listener could not start. Try the device code instead.';

  @override
  String get traktRequesting => 'Asking Trakt for a code…';

  @override
  String get traktSteps =>
      'Open this address in a browser, sign in to Trakt, and enter this code:';

  @override
  String get traktOpenPage => 'Open the page';

  @override
  String get traktCopyCode => 'Copy the code';

  @override
  String get traktWaiting => 'Waiting for you to confirm on the page…';

  @override
  String get traktDenied =>
      'The request was refused, or the code is no longer valid. Try again.';

  @override
  String get traktExpired => 'The code has expired. Try again.';

  @override
  String get traktBrowserTimeout => 'Trakt did not answer in time. Try again.';

  @override
  String get traktFailed =>
      'Could not get a code from Trakt. Check the Client ID and your network, then try again.';

  @override
  String get backupHint =>
      'A backup holds your servers and sign-ins, the app\'s settings, and the keys of the online services. Watch history is not included; it lives on your Emby server.';

  @override
  String get backupPassword => 'Backup password (optional)';

  @override
  String get backupPasswordHint =>
      'With a password the backup file is encrypted; enter the same password here to restore it. Without one, the sign-in tokens and keys in the file are not encrypted, so keep it safe.';

  @override
  String get backupLocal => 'Local file';

  @override
  String get backupSave => 'Back up to a file…';

  @override
  String get backupRestoreFile => 'Restore from a file…';

  @override
  String backupSaved(String path) {
    return 'Backed up to $path';
  }

  @override
  String get backupUploaded => 'Uploaded to WebDAV.';

  @override
  String webdavHint(String file) {
    return 'The backup is stored as $file in this folder. Each upload replaces the previous one.';
  }

  @override
  String get webdavUrl => 'Folder address';

  @override
  String get webdavUser => 'User name';

  @override
  String get webdavPassword => 'Password';

  @override
  String get webdavInsecure =>
      'This address is not encrypted (http). The WebDAV password and the backup travel in plain text. Use https if you can, or set a backup password.';

  @override
  String get webdavUpload => 'Upload a backup';

  @override
  String get webdavRestore => 'Restore from WebDAV';

  @override
  String get restoreConfirmTitle => 'Restore this backup?';

  @override
  String restoreConfirmTime(String time) {
    return 'Backed up at $time';
  }

  @override
  String get restoreConfirmBody =>
      'Restoring replaces the servers, settings and keys you have now, then returns to the home page.';

  @override
  String get restoreAction => 'Restore';

  @override
  String get backupErrorPasswordNeeded =>
      'This backup is protected by a password. Enter the backup password and restore again.';

  @override
  String get backupErrorWrongPassword =>
      'The backup password is wrong. Correct it and try again.';

  @override
  String get backupErrorInvalid =>
      'This is not a Seal Player backup, or the file is damaged.';

  @override
  String get backupErrorNewer =>
      'This backup was made by a newer version of Seal Player. Update the app, then restore.';

  @override
  String get backupErrorFile =>
      'The file could not be read or written. Try another location.';

  @override
  String get backupErrorOther =>
      'That did not work. The log has the details (Settings > About).';

  @override
  String get webdavErrorAddress =>
      'This is not a WebDAV address. Write https://host/folder.';

  @override
  String get webdavErrorAuth =>
      'WebDAV refused access. Check the user name and password.';

  @override
  String get webdavErrorMissing =>
      'No backup was found on WebDAV. Upload one first, or check the folder address.';

  @override
  String webdavErrorStatus(int code) {
    return 'WebDAV answered with an error ($code). Check the folder address.';
  }

  @override
  String get webdavErrorUnreachable =>
      'The WebDAV server cannot be reached. Check the address and your network.';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String aboutPlayer(String version) {
    return 'Playback engine: $version';
  }

  @override
  String get settingsLogs => 'Logs';

  @override
  String get settingsLogsHint =>
      'Tokens and passwords are masked in the logs. Attach the newest log file when you report a problem.';

  @override
  String get settingsCache => 'Cache';

  @override
  String get settingsCacheHint =>
      'Deletes cached images and lists. Your sign-ins and settings stay.';

  @override
  String get settingsClearCache => 'Clear the cache';

  @override
  String get settingsCacheCleared => 'Cache cleared.';

  @override
  String get settingsLicenses => 'Licenses';

  @override
  String get settingsLicensesHint =>
      'Seal Player is free software under version 3 of the GNU GPL (GPL-3.0-only, no \"or later\"). It uses MiSans fonts by Xiaomi, mpv, FFmpeg and the Vulkan Loader. The full texts and the source code address are in the license list.';

  @override
  String get settingsViewLicenses => 'Licenses and source';

  @override
  String settingsLicensesFlutter(int count) {
    return 'Licenses of Flutter and the packages ($count)';
  }

  @override
  String get traktNeedsClientId =>
      'This build has no Trakt Client ID, so sign-in is unavailable.';
}
