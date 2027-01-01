// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get libraryAll => 'All';

  @override
  String get libraryGenres => 'Genres';

  @override
  String get libraryTags => 'Tags';

  @override
  String get libraryFolders => 'Folders';

  @override
  String get libraryFilters => 'Filters';

  @override
  String libraryItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get serverListPrefs => 'List preferences';

  @override
  String get serverMore => 'More actions';

  @override
  String get serverEdit => 'Edit server';

  @override
  String get serverRemoveLocal => 'Remove from this PC';

  @override
  String get listNameAsc => 'Name: A to Z';

  @override
  String get listNameDesc => 'Name: Z to A';

  @override
  String get listCompact => 'Compact';

  @override
  String get listStandard => 'Standard';

  @override
  String get serverAlias => 'Display name on this PC';

  @override
  String get serverPort => 'Port';

  @override
  String get serverPath => 'Base path';

  @override
  String get serverLoginHint =>
      'Changing the address or account requires sign-in. Your saved password is never filled in.';

  @override
  String get serverUrlInvalid =>
      'Enter a valid HTTP or HTTPS server address, port and path.';

  @override
  String get serverEditConflict =>
      'Account changed or already exists. Reopen the entry or use Add server.';

  @override
  String get maximizeWindow => 'Maximize';

  @override
  String get refreshPage => 'Refresh this page';

  @override
  String get searchAllServers => 'Search all servers';

  @override
  String get cachedLibraries => 'Showing saved libraries';

  @override
  String get cachedHomeItems => 'Showing saved items';

  @override
  String get accountUnavailable =>
      'This server account is no longer available.';

  @override
  String get switchSearchToAll =>
      'Searching this server. Click to search all servers.';

  @override
  String get switchSearchToCurrent =>
      'Searching all servers. Click to search this server.';

  @override
  String get searchCurrent => 'Search this server';

  @override
  String get netSources => 'Subscriptions';

  @override
  String get netSourceLabel => 'Subscription name';

  @override
  String get netAdd => 'Add subscription';

  @override
  String get netEditSource => 'Edit subscription';

  @override
  String get netDelete => 'Delete subscription';

  @override
  String get netDeleteHint =>
      'Switch to another connection before deleting the active subscription.';

  @override
  String get netSave => 'Save';

  @override
  String get netRefresh => 'Refresh now';

  @override
  String get netVia => 'Refresh route';

  @override
  String get netCurrent => 'Current connection';

  @override
  String get netInterval => 'Refresh interval';

  @override
  String get netEnabled => 'Include in automatic refresh';

  @override
  String get netNever => 'Off';

  @override
  String netHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String get netGroup => 'Node group';

  @override
  String get netAll => 'All nodes';

  @override
  String get netFilter => 'Filter by node name';

  @override
  String get netLatency => 'Test latency';

  @override
  String get netUse => 'Use selected node';

  @override
  String get netEmpty => 'No subscriptions yet.';

  @override
  String get netNoMatches => 'No matching nodes.';

  @override
  String netSummary(int count, int skipped) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nodes available',
      one: '1 node available',
    );
    return '$_temp0 · $skipped unsupported or over the limit';
  }

  @override
  String get netSubHttp =>
      'Could not download the subscription. Ask your provider to check the link.';

  @override
  String get netSubTimeout =>
      'Subscription download timed out. Retry or change the download route.';

  @override
  String get netSubTls =>
      'Could not connect securely to the subscription site. Check the clock on your PC or contact your provider.';

  @override
  String get netSubDownload =>
      'The download route could not complete the request. Check your connection or try another route.';

  @override
  String get netSubRoute =>
      'Could not connect. Check your connection and try again.';

  @override
  String get netSubRedirect =>
      'This link redirects to a page we can’t download safely. Ask your provider for a direct link.';

  @override
  String get netSubSize =>
      'The subscription exceeds the 2 MiB limit. Use a smaller subscription.';

  @override
  String get netSubEncoding =>
      'Could not open the subscription file. Download it again or ask your provider for an uncompressed file.';

  @override
  String get netSubDocument =>
      'Use a Clash subscription that includes nodes or a list of node links.';

  @override
  String get netSubNodes =>
      'No usable nodes were found. Check the subscription format with your provider.';

  @override
  String get netSubDuplicate =>
      'This subscription already exists. Select it and refresh instead.';

  @override
  String get netSubFull =>
      'You can save up to 32 subscriptions. Remove an unused subscription first.';

  @override
  String get netSubProbe =>
      'Could not connect through this node. Try again or choose another one.';

  @override
  String get netSubSave =>
      'Could not save the network settings locally. Check disk space and write permissions.';

  @override
  String get netSubAddress =>
      'Invalid subscription address. Use the full HTTPS subscription URL.';

  @override
  String get netFailedKeep =>
      'Could not apply the change. Your previous connection and saved list are unchanged.';

  @override
  String get netDeferred =>
      'The current node changed. The update will be checked again after playback.';

  @override
  String get netReplaced =>
      'The selected node was removed. A reachable node in the same group is now active.';

  @override
  String get netMissingGroup =>
      'The selected node is gone and no replacement is available in its group. The previous list is still in use.';

  @override
  String get netRoute => 'Connection';

  @override
  String get netSetupTitle => 'Set up your network';

  @override
  String get setupWelcome => 'Welcome to Seal Player';

  @override
  String get netSetupIntro =>
      'Choose how Seal Player connects. Sign-in and library requests wait until you confirm.';

  @override
  String get netMigrate =>
      'Review your previous proxy settings before continuing. Your servers and sign-ins stay unchanged.';

  @override
  String get netDirect => 'Direct';

  @override
  String get netSystem => 'Follow system proxy';

  @override
  String get netSubscription => 'Built-in proxy';

  @override
  String get netInherit => 'Follow default';

  @override
  String get netEmbyDefault => 'Follow Emby default';

  @override
  String get netServerExit => 'Server network route';

  @override
  String get netDefaultExit => 'Default network route';

  @override
  String get netSystemOff => 'System proxy off · direct';

  @override
  String get netNeedNode =>
      'Activate a subscription and select a node in Subscriptions first.';

  @override
  String get netInactive => 'Subscription saved but not active.';

  @override
  String get netActivate => 'Activate';

  @override
  String get netPlaying => 'Stop playback before making this change.';

  @override
  String get netManual => 'Use the saved manual upstream';

  @override
  String get netUrl => 'HTTPS subscription URL';

  @override
  String get netBootstrap => 'Download subscription using';

  @override
  String get netFetch => 'Fetch nodes';

  @override
  String get netChoose => 'Select a node';

  @override
  String get netConnect => 'Confirm and connect';

  @override
  String get netStarting => 'Connecting to the network…';

  @override
  String get netError =>
      'Could not connect to your library. Try again or choose another connection.';

  @override
  String get netSystemError =>
      'Check your Windows proxy settings or choose another connection.';

  @override
  String get netFetchError =>
      'No usable nodes were found. Check the subscription link or try a different connection.';

  @override
  String get netEdit => 'Change connection';

  @override
  String get netActive => 'Ready to connect';

  @override
  String get netInvalid =>
      'Saved network configuration is missing or unreadable. Choose a connection again.';

  @override
  String get netScope =>
      'Windows proxy settings are read only. This does not change how other apps connect.';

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
      'Sign in to this account again to access your libraries.';

  @override
  String get errorForbidden => 'Access denied. Check your account permissions.';

  @override
  String get signInAgain => 'Sign in again';

  @override
  String get signInAccountChanged =>
      'The server or account has changed. Your saved sign-in was kept.';

  @override
  String get errorUnreachable =>
      'Can\'t reach the server. Check your network, or switch to another route.';

  @override
  String get errorCertificate =>
      'The server\'s certificate isn\'t trusted. If you trust this server, you can change its certificate setting in the server list.';

  @override
  String errorServer(int code) {
    return 'The server returned an error ($code). Try again later.';
  }

  @override
  String get emptyList => 'Nothing here yet';

  @override
  String get sortName => 'Title';

  @override
  String get sortDateAdded => 'Date added';

  @override
  String get sortReleaseDate => 'Premiere date';

  @override
  String get sortRating => 'Community rating';

  @override
  String get sortUpdated => 'Date updated';

  @override
  String get sortCritics => 'Critic rating';

  @override
  String get sortYear => 'Production year';

  @override
  String get sortOfficial => 'Official rating';

  @override
  String get sortPlayed => 'Date played';

  @override
  String get sortRuntime => 'Runtime';

  @override
  String get sortRandom => 'Random';

  @override
  String get sortMenu => 'Sort';

  @override
  String get sortReverseHint =>
      'Select the current sort again to reverse the order.';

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
  String get viewDetails => 'View details';

  @override
  String get episodeDetails => 'Episode details';

  @override
  String get backToSeriesHome => 'Back to series home';

  @override
  String get overviewExpand => 'Show more';

  @override
  String get overviewCollapse => 'Show less';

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
  String get loginTitle => 'Add an Emby server';

  @override
  String get loginSubtitle => 'Connect your library';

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
      'This removes the sign-in, routes and local watch history for this account. Watch history on the server is not affected.';

  @override
  String get serverCurrent => 'In use';

  @override
  String get serverUse => 'Switch to this server';

  @override
  String get serverRoutes => 'Routes';

  @override
  String get routeManage => 'Manage routes';

  @override
  String routeAccount(String name, String username) {
    return '$name · $username (uses the current account)';
  }

  @override
  String get routeReuse =>
      'Using the current account. No need to enter your password again.';

  @override
  String get routeEdit => 'Edit route';

  @override
  String get routeSave => 'Save route';

  @override
  String get routeCurrent => 'Current';

  @override
  String get routeProbe => 'Test latency';

  @override
  String get routeUnreachable => 'Unreachable';

  @override
  String get routeIgnoreCert => 'Certificate ignored';

  @override
  String get routeConflict =>
      'The route already exists, the account or server does not match, or the list has changed. Check the address and account and try again.';

  @override
  String get routeConfirmRemove => 'Delete this route?';

  @override
  String get routeAdd => 'Add route';

  @override
  String get routeRemove => 'Delete route';

  @override
  String get routeName => 'Route name (optional)';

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
  String get playerPinWindow => 'Keep player on top';

  @override
  String get playerUnpinWindow => 'Stop keeping player on top';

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
  String get playerVolumeBoost => 'Boost';

  @override
  String get playerMore => 'More controls';

  @override
  String get playerSettings => 'Settings';

  @override
  String get playerStats => 'Playback stats';

  @override
  String get playerEpisodes => 'Episodes';

  @override
  String get playerEpisodesFull => 'Full details';

  @override
  String get playerEpisodesNumber => 'Numbers only';

  @override
  String get playerPrimarySubtitle => 'Primary subtitle';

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
      'Loading is taking a while. Try switching routes in the playback controls.';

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
      'Enter the key for this source in Settings > Subtitles.';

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
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads',
      one: '1 download',
    );
    return '$_temp0';
  }

  @override
  String get subStyleTitle => 'Subtitle style';

  @override
  String get subStyleAssNote =>
      'ASS and SSA subtitles include their own styling. Choose how to override it in Settings > Subtitles.';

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
      'Enter your dandanplay AppId and AppSecret in Settings > Danmaku.';

  @override
  String get danmakuLoading => 'Loading danmaku…';

  @override
  String danmakuLoaded(String title, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comments',
      one: '1 comment',
    );
    return '$title · $_temp0';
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
  String get danmakuKeywordsHint =>
      'Separate words with commas or line breaks. Use /pattern/ for a regular expression.';

  @override
  String get settingsPlayback => 'Playback settings';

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
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files in this folder.',
      one: '1 file in this folder.',
    );
    return 'Put .ttf, .otf or .ttc files in this folder. They will be available the next time you play a video. $_temp0';
  }

  @override
  String get settingsOpenFolder => 'Open folder';

  @override
  String get settingsMpvConf => 'Custom playback options (mpv.conf)';

  @override
  String get settingsMpvConfHint =>
      'Use one name=value pair per line. These options take priority over the settings above, starting with the next playback.';

  @override
  String settingsMpvConfIgnored(String names) {
    return 'These options are unsupported or managed by the player and were skipped: $names';
  }

  @override
  String get settingsOnlineSub => 'Online subtitle sources';

  @override
  String get settingsOpenSubtitlesKey => 'OpenSubtitles API key';

  @override
  String get settingsAssrtToken => 'ASSRT token';

  @override
  String get settingsDandanAppId => 'dandanplay AppId';

  @override
  String get settingsDandanAppSecret => 'dandanplay AppSecret';

  @override
  String get settingsSecretsHint =>
      'Windows encrypts these keys and stores them separately.';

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
  String get settingsGeneral => 'Preferences';

  @override
  String get settingsGroupApplication => 'General';

  @override
  String get settingsGroupPlayback => 'Player';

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
  String get proxyEmby => 'Emby servers';

  @override
  String get proxyEmbyHint => 'Covers the API, images and video.';

  @override
  String get proxyOthers => 'Other services';

  @override
  String get proxyOthersHint =>
      'Trakt, Simkl, WeTrakr, OpenSubtitles, ASSRT, dandanplay and WebDAV.';

  @override
  String get proxyHint =>
      'Only HTTP proxies are supported, not SOCKS. Changes apply to later requests and to the next playback.';

  @override
  String get settingsCertificates => 'Certificates';

  @override
  String get certificatesIgnore => 'Ignore certificate errors for this server';

  @override
  String get serverProxyPrivate =>
      'Use the selected route for private addresses too (except loopback)';

  @override
  String get certificatesHint =>
      'Turn this on only when your server uses a self-signed certificate.';

  @override
  String get certificatesConfirmTitle => 'Ignore certificate errors?';

  @override
  String get certificatesConfirmBody =>
      'The app will stop verifying this server\'s identity on its routes. Someone could impersonate it and capture your sign-in. Other servers are not affected.';

  @override
  String get certificatesConfirm => 'Turn on anyway';

  @override
  String get traktHint =>
      'Sync at the selected progress or when you mark a title as watched. You can pause syncing and stay signed in.';

  @override
  String traktSignIn(String service) {
    return 'Sign in to $service';
  }

  @override
  String get traktSignOut => 'Sign out';

  @override
  String traktSignedIn(String service) {
    return 'Signed in to $service';
  }

  @override
  String traktSignedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String traktPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count watched items waiting to sync',
      one: '1 watched item waiting to sync',
    );
    return '$_temp0';
  }

  @override
  String get traktSyncNow => 'Sync now';

  @override
  String get traktBrowserSignIn => 'Sign in with browser';

  @override
  String get traktDeviceSignIn => 'Use a device code';

  @override
  String get traktBrowserSteps =>
      'Sign in through your browser, then return to this window.';

  @override
  String get traktSignInUnavailable =>
      'Browser sign-in is unavailable. Try a device code.';

  @override
  String get traktRequesting => 'Requesting a code…';

  @override
  String get traktSteps =>
      'Open this page in your browser, sign in and enter the code below.';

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
  String get traktBrowserTimeout => 'Sign-in timed out. Please try again.';

  @override
  String get traktFailed =>
      'Could not sign in. Check your connection and try again.';

  @override
  String get backupHint =>
      'Backups include all servers (including private ones), sign-ins, settings and service keys. Local watch history is excluded.';

  @override
  String get backupPassword => 'Backup password (optional)';

  @override
  String get backupPasswordHint =>
      'Set a password to encrypt the backup. Enter it here again to restore. If you leave it blank, anyone with the file can read your sign-in details and keys.';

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
      'Restoring replaces servers, settings and keys and deletes local watch history for removed accounts. You will then return to the home page.';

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
    return 'App version: $version';
  }

  @override
  String aboutPlayer(String version) {
    return 'MPV player version: $version';
  }

  @override
  String aboutRevision(String revision) {
    return ' ($revision)';
  }

  @override
  String get aboutProject => 'View Seal Player on GitHub';

  @override
  String get aboutUpdates => 'Updates';

  @override
  String get aboutStoreUpdates => 'Microsoft Store manages updates';

  @override
  String get aboutOpenStore => 'Open Microsoft Store';

  @override
  String get aboutStoreFailed =>
      'Couldn\'t open Microsoft Store. Open it from the Start menu to check for updates.';

  @override
  String get aboutCheck => 'Check for updates';

  @override
  String get aboutCheckingButton => 'Checking…';

  @override
  String get aboutChecking => 'Checking for updates…';

  @override
  String get aboutLatest => 'You\'re up to date';

  @override
  String aboutAvailable(String version, String page) {
    return 'Version $version is available ($page)';
  }

  @override
  String get aboutReleasePage => 'Release page';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateLater => 'Later';

  @override
  String get updateAvailableHint =>
      'Your servers, settings and watch history will be kept.';

  @override
  String get updateUnknownInstall =>
      'Couldn’t identify this installation. Update manually from the release page.';

  @override
  String get updateNoAsset =>
      'No verified package is available. Update manually from the release page.';

  @override
  String updateDownload(String version) {
    return 'Downloading $version';
  }

  @override
  String updateDownloaded(String version) {
    return '$version downloaded';
  }

  @override
  String get updateSaved =>
      'You can install this update now or after restarting.';

  @override
  String get updateProxy =>
      'Downloads use the player’s network and proxy settings.';

  @override
  String get updateVerifying => 'Verifying the download…';

  @override
  String get updateInstalling => 'Preparing the update…';

  @override
  String get updateFailed =>
      'Download interrupted. Check your connection and try again.';

  @override
  String get updateCancelled => 'Download cancelled.';

  @override
  String get updateStorage =>
      'Couldn’t save the update. Check free space and write access, then try again.';

  @override
  String get updateNetworkChanged =>
      'Network or proxy settings changed. Start the download again.';

  @override
  String get updateInvalid =>
      'The update failed verification. Download it again.';

  @override
  String get updateLaunchFailed =>
      'Couldn’t open the installer. Try again or update manually from the release page.';

  @override
  String get updateBlocked =>
      'Can’t safely replace the player files. Check folder permissions, open files and free space, or update manually from the release page.';

  @override
  String get updateReady => 'Update downloaded';

  @override
  String get updateInstalled => 'Installed';

  @override
  String get updatePortable => 'Portable';

  @override
  String updateSetupPrompt(String version) {
    return 'Seal Player $version is ready. Close the player and open the installer now?';
  }

  @override
  String get updateSetupDetail =>
      'The installer will keep your servers, settings and watch history. You can reopen the player from the installer when it finishes.';

  @override
  String updatePortablePrompt(String version) {
    return 'Seal Player $version is ready. Close the player and replace its files now?';
  }

  @override
  String get updatePortableDetail =>
      'The updater will replace the player files and reopen Seal Player. Your servers, settings and watch history will stay where they are.';

  @override
  String get updatePortableWarning =>
      'If the update fails, the previous version will be kept. Keep your computer on during the update.';

  @override
  String get updateActivePlayback =>
      'Playback will stop and your position will be saved.';

  @override
  String get updateActiveDownloads =>
      'Offline downloads will pause. You can resume them afterwards.';

  @override
  String get updateActiveRoom => 'You’ll leave the current watch party.';

  @override
  String get updateBusy =>
      'Another task is in progress. Try again in a moment.';

  @override
  String get updateEstimating => 'Estimating time left…';

  @override
  String get aboutCheckUnknown =>
      'Can\'t confirm whether an update is available';

  @override
  String get aboutCheckFailed =>
      'Couldn\'t check for updates. Check your connection and try again.';

  @override
  String get aboutChanges => 'Release notes';

  @override
  String get aboutChangesLoading => 'Loading release notes…';

  @override
  String get aboutChangesEmpty =>
      'There are no release notes for this version.';

  @override
  String get aboutChangesFailed =>
      'Couldn\'t load the release notes. Please try again later.';

  @override
  String get aboutVisitReleases => 'View release on GitHub';

  @override
  String get settingsLogs => 'Logs';

  @override
  String get settingsLogsHint =>
      'Sign-in details and passwords are hidden in logs. Attach the latest log when reporting a problem.';

  @override
  String get settingsCache => 'Cache';

  @override
  String get settingsClearCache => 'Clear cache';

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
      'Trakt sign-in is unavailable in this version.';

  @override
  String get roomPlaybackFailed =>
      'Cannot play this video right now. Try again or switch routes.';

  @override
  String get watchTogether => 'Watch together';

  @override
  String get beaconLinkRoom => 'Connected to a room';

  @override
  String get beaconLinkReady => 'Connected to the server, no room joined';

  @override
  String get beaconLinkDown => 'Not connected';

  @override
  String get roomVersionMissing =>
      'The selected version is unavailable. Choose another version below.';

  @override
  String versionNumber(Object number) {
    return 'Version $number';
  }

  @override
  String get roomConfirmSite => 'Check the sign-in site';

  @override
  String get roomSite => 'Watch party site';

  @override
  String get roomSignInHere => 'You will sign in here';

  @override
  String get roomGrantAccess => 'The player will get access to';

  @override
  String get roomContinueBrowser => 'Continue in browser';

  @override
  String get roomSwitchSite => 'Switch watch party site';

  @override
  String roomSwitchSitePrompt(Object currentSite, Object site, Object code) {
    return 'Sign out of $currentSite and sign in here instead?\n\n$site\nRoom code $code';
  }

  @override
  String get roomSwitchConfirm => 'Sign out and switch';

  @override
  String get roomSiteAddress => 'Sync server address';

  @override
  String get roomAppId => 'App ID';

  @override
  String get roomAccountService => 'Account and service';

  @override
  String get roomServiceHint =>
      'Changes to the server or app ID take effect the next time you sign in.';

  @override
  String get roomSignOutHint =>
      'Leave the room in the Watch together panel before signing out.';

  @override
  String get roomChangeServer => 'Change server';

  @override
  String get roomRestoreDefaults => 'Restore defaults';

  @override
  String get roomSyncSettings => 'Sync settings';

  @override
  String roomTolerance(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: '$seconds seconds',
      one: '1 second',
    );
    return 'Allowed difference · $_temp0';
  }

  @override
  String get roomToleranceHint =>
      'Within this range, the player won’t start adjusting speed or jump to a different time.';

  @override
  String get roomSyncSmooth => 'Catch up smoothly (recommended)';

  @override
  String get roomSyncSmoothHint =>
      'Speed up or slow down gently. Jump to the lead player’s position for larger gaps.';

  @override
  String get roomSyncJump => 'Jump to match';

  @override
  String get roomSyncJumpHint =>
      'Jump to the lead player’s position when the gap exceeds your limit.';

  @override
  String get roomSyncPlayPause => 'Sync play and pause only';

  @override
  String get roomSyncPlayPauseHint =>
      'Follow video changes, play and pause. Select Match position in the Watch together panel to catch up.';

  @override
  String get roomAlign => 'Match position';

  @override
  String get roomBrowserLogin => 'Sign in with browser';

  @override
  String get roomBufferPolicy => 'When someone is buffering';

  @override
  String get roomSeparate => 'Others keep watching';

  @override
  String get roomWaitAll => 'Wait for everyone';

  @override
  String get roomHostDecides => 'Host decides';

  @override
  String get roomPassword => 'Room password (optional)';

  @override
  String get roomCreate => 'Create Emby room and play';

  @override
  String get roomInvitationHint => 'Room code or invitation link';

  @override
  String get roomInvite => 'Invitation';

  @override
  String get roomSingleInvite => 'One-time invitation';

  @override
  String get roomJoin => 'Join room';

  @override
  String get roomSwitchInvite => 'Switch to the invited site';

  @override
  String roomWaitApproval(Object number) {
    return 'Waiting for approval. Share request number $number with the host.';
  }

  @override
  String get roomExportTitle => 'Export connection diagnostics';

  @override
  String get roomSaveFile => 'Save diagnostics';

  @override
  String get roomPending => 'Waiting for a measurement';

  @override
  String get roomDiagnostics => 'Connection diagnostics';

  @override
  String roomConnection(Object transport) {
    return 'Connection: $transport';
  }

  @override
  String get roomHttpOnly => 'Use the backup connection only';

  @override
  String roomReconnects(Object reconnects, Object downgrades) {
    return 'Reconnects $reconnects · Fallbacks $downgrades';
  }

  @override
  String roomRetries(Object upgradeFailures, Object retries) {
    return 'Failed switches to the main connection: $upgradeFailures · Retries: $retries';
  }

  @override
  String roomTiming(Object clockSamples, Object time) {
    return 'Time checks: $clockSamples / 3 · Fastest response: $time';
  }

  @override
  String roomDelay(Object delay) {
    return 'Last sync delay: $delay';
  }

  @override
  String roomEvents(Object applied, Object corrections) {
    return 'Updates received: $applied · Playback adjustments: $corrections';
  }

  @override
  String get roomExport => 'Export diagnostics';

  @override
  String get roomSaved => 'Diagnostics saved';

  @override
  String get roomCopy => 'Copy room code';

  @override
  String get roomReconnect => 'Connection lost. Reconnecting…';

  @override
  String get roomRetryNow => 'Retry now';

  @override
  String get roomChooseLead => 'Choose a player for everyone to follow.';

  @override
  String get roomWaitLead => 'Waiting for the host to choose a lead player.';

  @override
  String get roomLeadOffline =>
      'The lead player is offline. Wait for it to reconnect or ask the host to choose another.';

  @override
  String get roomLeading => 'Everyone follows playback on this device.';

  @override
  String get roomWaitSync => 'Waiting for the lead player to catch up…';

  @override
  String get roomFollowing => 'Following the lead player.';

  @override
  String get roomFallback =>
      'You can keep watching on the backup connection. We’ll switch back automatically.';

  @override
  String get roomRenew => 'Sign in again to keep watching';

  @override
  String get roomShareHint =>
      'Start a video, then open Watch together at the top of the player to share it.';

  @override
  String get roomWaitVideo => 'Waiting for someone to choose a video.';

  @override
  String roomSharePlay(Object title) {
    return 'Share and play $title';
  }

  @override
  String roomAcceptSeek(Object position) {
    return 'Seek to $position';
  }

  @override
  String get roomAcceptPause => 'Accept pause';

  @override
  String get roomAcceptPlay => 'Accept play';

  @override
  String roomWaitBuffer(int buffering) {
    return 'Waiting for everyone to be ready. Devices buffering: $buffering.';
  }

  @override
  String roomHostBuffer(int buffering) {
    String _temp0 = intl.Intl.pluralLogic(
      buffering,
      locale: localeName,
      other: '$buffering devices are buffering.',
      one: '1 device is buffering.',
    );
    return '$_temp0 The host decides when to pause.';
  }

  @override
  String roomContinueBuffer(int buffering) {
    return 'Devices buffering: $buffering. Everyone else can keep watching.';
  }

  @override
  String get roomHold => 'Keep paused';

  @override
  String get roomLeave => 'Leave room';

  @override
  String get roomCloseConfirm => 'Confirm closing for everyone';

  @override
  String get roomClose => 'Close room';

  @override
  String get roomMissingAccount =>
      'Sign in to the same Emby server in server settings.';

  @override
  String get roomChooseAccount =>
      'Choose an Emby account to play the selected video.';

  @override
  String get roomAccount => 'Emby account';

  @override
  String get roomRoute => 'Route';

  @override
  String get roomMatch => 'Match and play';

  @override
  String get roomSyncPlay => 'Play in sync';

  @override
  String get roomOtherVersions => 'Other versions';

  @override
  String get roomOnlinePlay => 'Stream online';

  @override
  String get roomDownloadDiffers =>
      'The downloaded version or runtime differs from the room. Playback may drift. Check the version before choosing.';

  @override
  String get roomDownloadMissing =>
      'The file is missing or unreadable. Download it again or stream online.';

  @override
  String get roomDownloadIdentity =>
      'Connect to the original Emby server to verify this download. You can still watch it offline on your own.';

  @override
  String get roomDownloadHidden =>
      'Watch Together cannot access this download. Make sure the original account is visible and try again.';

  @override
  String get roomThisDevice => 'This device';

  @override
  String get roomWeb => 'Web';

  @override
  String get roomPlayer => 'Player';

  @override
  String get roomOffline => 'Offline';

  @override
  String get roomLoading => 'Loading';

  @override
  String get roomReady => 'Ready';

  @override
  String get roomNoVideo => 'Video not found';

  @override
  String roomBufferSeconds(int seconds) {
    return 'Buffering for ${seconds}s';
  }

  @override
  String get roomOnline => 'Online';

  @override
  String get roomLead => 'Lead player';

  @override
  String get roomMakeLead => 'Make lead player';

  @override
  String get roomErrorInvalidAddress =>
      'Enter the home page address of your watch party site, such as https://beacon.example.com.';

  @override
  String get roomErrorWebOnly =>
      'This site only supports web sign-in. Ask the site administrator to enable player sign-in.';

  @override
  String get roomErrorNativeId =>
      'Check the server address and app ID in Watch together settings.';

  @override
  String get roomErrorLoginChanged =>
      'Sign-in settings changed. Leave the room and sign in again.';

  @override
  String get roomErrorInvalidIssuer =>
      'The sign-in site differs from the one you confirmed. Check the address or contact the site administrator.';

  @override
  String get roomErrorPortBusy =>
      'The player cannot receive the sign-in result right now. Close other sign-in windows and try again.';

  @override
  String get roomErrorTimeout =>
      'Sign-in did not finish. Try again and confirm in your browser.';

  @override
  String get roomErrorInvalidAccess => 'Sign in again to renew your access.';

  @override
  String get roomErrorLeaveFirst => 'Please leave the current room first.';

  @override
  String get roomErrorAccountRestricted =>
      'Contact the site administrator to restore access to watch parties.';

  @override
  String get roomErrorApiScope =>
      'Ask the site administrator to enable watch parties for your account, then sign in again.';

  @override
  String get roomErrorInvalidSession =>
      'This device has left the room. Join again if the room is still open.';

  @override
  String get roomErrorInvalidCode =>
      'Enter an eight-character room code or an invitation link.';

  @override
  String get roomErrorDifferentInstance =>
      'Switch to the site in the invitation before joining.';

  @override
  String get roomErrorInvalidPassword =>
      'Check the room password with the host and try again.';

  @override
  String get roomErrorInvalidInvite =>
      'This invitation is invalid or expired. Ask the host for a new link.';

  @override
  String get roomErrorUnavailable =>
      'Cannot reach the watch party service. Check your connection and try again.';

  @override
  String get roomErrorDeniedJoin =>
      'Your request was declined. Contact the host.';

  @override
  String get roomErrorRetryApproval => 'Reconnecting to check this request.';

  @override
  String get roomErrorRequestClosed => 'This request expired. Join again.';

  @override
  String get roomErrorExport => 'Could not save diagnostics. Try again.';

  @override
  String get roomErrorLocked => 'Ask the host to unlock the room.';

  @override
  String get roomErrorRoomFull => 'The room is full. Try joining later.';

  @override
  String get roomErrorNotFound => 'Check the room code and try joining again.';

  @override
  String get roomErrorForbidden => 'Ask the host for permission to do this.';

  @override
  String get roomErrorOwnerRequired =>
      'Transfer ownership or close the room first.';

  @override
  String get roomErrorMissingServer =>
      'Could not identify the Emby server. Check your account and connection.';

  @override
  String get roomErrorWrongServer =>
      'Return to the room and select an account on the same Emby server.';

  @override
  String get roomErrorNoMedia =>
      'No playable version. Try another account on this server or ask the host to change media.';

  @override
  String get roomErrorUnsupportedRoom =>
      'This player supports Emby videos. Join a room that uses the same Emby server.';

  @override
  String get roomErrorUnsupported =>
      'Check the website address or ask its administrator about player support.';

  @override
  String get roomErrorStorage =>
      'Could not save your sign-in on this device. Try again later.';

  @override
  String get roomErrorRateLimited => 'Too many attempts. Try again later.';

  @override
  String get roomErrorStaleSource => 'The room changed. Choose again.';

  @override
  String get roomErrorFailed => 'That did not work. Please try again later.';

  @override
  String get playSeparator => ':';

  @override
  String get detailCached =>
      'Could not refresh details. Showing the available information.';

  @override
  String get detailSourceFailed => 'Could not load media sources.';

  @override
  String get trackSelected => 'Current selection';

  @override
  String get trackType => 'Type';

  @override
  String get trackIndex => 'Index';

  @override
  String get trackDisplayTitle => 'Display title';

  @override
  String get trackDisplayLanguage => 'Display language';

  @override
  String get trackCodec => 'Codec';

  @override
  String get trackBitrate => 'Bitrate';

  @override
  String get trackDynamicRange => 'Dynamic range';

  @override
  String get trackBitDepth => 'Bit depth';

  @override
  String get trackPixelFormat => 'Pixel format';

  @override
  String get trackWidth => 'Width';

  @override
  String get trackHeight => 'Height';

  @override
  String get trackAspectRatio => 'Aspect ratio';

  @override
  String get trackFrameRate => 'Frame rate';

  @override
  String get trackProfile => 'Profile';

  @override
  String get trackVideoType => 'Video type';

  @override
  String get trackColorSpace => 'Color space';

  @override
  String get trackTransfer => 'Transfer';

  @override
  String get trackPrimaries => 'Primaries';

  @override
  String get trackChannels => 'Channels';

  @override
  String get defaultLabel => 'Default';

  @override
  String get trackExternal => 'External';

  @override
  String get trackForced => 'Forced';

  @override
  String get removeContinueFailed => 'Could not remove';

  @override
  String get removeContinue => 'Remove from Continue Watching';

  @override
  String get removedContinue => 'Removed from Continue Watching';

  @override
  String get directLink => 'Playback direct link';

  @override
  String get directLinkHint =>
      'This version can be opened in an external player. Only the address origin is shown by default.';

  @override
  String get copied => 'Copied';

  @override
  String get copy => 'Copy';

  @override
  String get directLinkWarning =>
      'Anyone with this link can play the video without signing in. The link may stop working if the server address or sign-in details change.';

  @override
  String get hide => 'Hide';

  @override
  String get show => 'Show';

  @override
  String chapterNumber(Object number) {
    return 'Chapter $number';
  }

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get producer => 'Producer';

  @override
  String get castCrew => 'Cast & crew';

  @override
  String get studios => 'Studios';

  @override
  String get linkFailed => 'Could not open link';

  @override
  String get externalLinks => 'External links';

  @override
  String episodeMissing(Object number) {
    return 'Episode $number was not found.';
  }

  @override
  String get ok => 'OK';

  @override
  String seasonCount(int count) {
    return 'Seasons ($count)';
  }

  @override
  String get seasonsEmpty => 'This series has no seasons.';

  @override
  String get seasonEmpty => 'This season has no episodes.';

  @override
  String get backToSeasons => 'Back to seasons';

  @override
  String get jumpToEpisode => 'Jump to episode';

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0';
  }

  @override
  String get moreFromSeason => 'More from this season';

  @override
  String get episodeNumber => 'Episode number';

  @override
  String get jump => 'Jump';

  @override
  String get showPrivateServers => 'Show private servers';

  @override
  String get libraryStats => 'Library statistics';

  @override
  String get libraryStatsFailed =>
      'Some counts could not be loaded. Refresh to try again.';

  @override
  String get statsRefresh => 'Refresh';

  @override
  String get statsSingleVersion => 'Without multiple versions';

  @override
  String get statsMultiVersion => 'Including multiple versions';

  @override
  String get serverCertificateWarning =>
      'Only this HTTPS route will skip certificate verification. Someone could impersonate the server and intercept your sign-in.';

  @override
  String get serverUsernameRequired => 'Enter a username.';

  @override
  String get serverTestError =>
      'Test failed. Check the server address and account.';

  @override
  String get fieldRequired => ', required';

  @override
  String get serverUseHttps => 'Use HTTPS';

  @override
  String get serverIgnoreCert => 'Ignore certificate errors for this route';

  @override
  String get serverKeepLogin => 'Keep current sign-in';

  @override
  String get serverBlankPassword => 'Blank if passwordless';

  @override
  String get serverVerifyRoute =>
      'Verify this account once. Your password will be encrypted on this device for future routes.';

  @override
  String get serverConnectionStep => 'Connection';

  @override
  String get serverDetailsStep => 'Details';

  @override
  String get serverSaveConnection => 'Save connection';

  @override
  String get serverSaveConfig => 'Save settings';

  @override
  String get serverPreviousStep => 'Go back';

  @override
  String get serverSkipCheck => 'Continue to network settings and notes';

  @override
  String get serverSettings => 'Server settings';

  @override
  String get serverServices => 'Related services';

  @override
  String get serverNetwork => 'Network settings';

  @override
  String get serverNote => 'Note';

  @override
  String get serverPrivate => 'Private server';

  @override
  String get serverTest => 'Test';

  @override
  String get serverTestOk => 'Test succeeded';

  @override
  String get serverTestFailed => 'Test failed';

  @override
  String get add => 'Add';

  @override
  String get editServerNote => 'Edit note';

  @override
  String get passwordRequired => 'Enter your current and new passwords.';

  @override
  String get passwordMismatch => 'The new passwords do not match.';

  @override
  String get passwordIncorrect =>
      'Check your current password or sign in again.';

  @override
  String get passwordRejected =>
      'The server rejected the change. Check your current password and the new password requirements.';

  @override
  String get passwordUnavailable =>
      'This server does not support changing passwords here.';

  @override
  String get passwordChangeFailed =>
      'Password change failed. Check your connection and try again.';

  @override
  String get changePassword => 'Change password';

  @override
  String get passwordChanged => 'Server password changed.';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get repeatPassword => 'Confirm new password';

  @override
  String get serverRemovalIncomplete => 'Could not fully remove account';

  @override
  String get noVisibleServers => 'No visible servers';

  @override
  String get manualSort => 'Manual order';

  @override
  String get lastWatched => 'Last watched';

  @override
  String get hideWatchedDate => 'Hide last watched date';

  @override
  String get makePrivate => 'Make private';

  @override
  String get watchHistory => 'Watch history';

  @override
  String get playStrmDirect => 'Play STRM directly';

  @override
  String get disablePreload => 'Disable image preloading';

  @override
  String get watchedToday => 'Watched today';

  @override
  String get watchedYesterday => 'Watched yesterday';

  @override
  String watchedDaysAgo(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Watched $days days ago',
      one: 'Watched yesterday',
    );
    return '$_temp0';
  }

  @override
  String get historyCurrent => 'History is up to date';

  @override
  String historyUpdated(int count) {
    return 'Updated $count';
  }

  @override
  String get historySyncFailed => 'Sync failed. Local history is unchanged.';

  @override
  String get historyClearConfirm => 'Clear local history for this account?';

  @override
  String get historyDeleteConfirm => 'Delete this local entry?';

  @override
  String get historyDeleteHint =>
      'Only local records are deleted. The next manual sync can restore entries from Emby.';

  @override
  String get clear => 'Clear';

  @override
  String get delete => 'Delete';

  @override
  String get historyDeleteFailed => 'Could not delete. Try again.';

  @override
  String get historyEmpty => 'No local watch history';

  @override
  String get historyClear => 'Clear local history';

  @override
  String get historySync => 'Sync';

  @override
  String get historyDelete => 'Delete local entry';

  @override
  String get netManageCore => 'Network service';

  @override
  String get netStopped => 'Stopped';

  @override
  String get netRunningSince => 'Running since';

  @override
  String get netRestart => 'Restart service';

  @override
  String get netConfiguration => 'Networking';

  @override
  String get netIpv6Hint => 'Allow the player to connect to IPv6 addresses.';

  @override
  String get netDns => 'Use system DNS';

  @override
  String get netDnsHint => 'Use Windows settings to look up website addresses.';

  @override
  String get netRestartHint =>
      'Changing these settings will restart the network connection.';

  @override
  String get netLatencyTests => 'Latency checks';

  @override
  String get netTestOptions => 'Test URL and timeout';

  @override
  String get netTestSettings => 'Test settings';

  @override
  String get netConcurrent => 'Nodes to test at once';

  @override
  String get netLogging => 'Logging';

  @override
  String get netLogLevel => 'Log level';

  @override
  String get netLogLimit => 'Entries to keep';

  @override
  String get netLogRetention =>
      'Logs clear when you close the player or restart the network service.';

  @override
  String get netGeoData => 'Location data';

  @override
  String get netGeoBundled => 'Using built-in data';

  @override
  String get netUpdated => 'Updated';

  @override
  String get netUpdateNow => 'Update now';

  @override
  String get netGeoHint =>
      'Rule mode includes built-in data. Update from MetaCubeX to get the latest version. The player will reconnect afterward.';

  @override
  String get netResetTitle => 'Reset unavailable selections?';

  @override
  String get netResetHint =>
      'Your previous choices for these groups are unavailable. Updating will reset them and may change your connection.';

  @override
  String get netResetUpdate => 'Reset and update';

  @override
  String get netLocalProfile => 'Local profile';

  @override
  String get netFeed => 'Subscription';

  @override
  String netFeedSummary(int count, int rules) {
    return 'Nodes: $count · Rules: $rules';
  }

  @override
  String get listSeparator => ', ';

  @override
  String netFeedInUse(Object uses) {
    return 'In use by $uses. Change the route before deleting this subscription.';
  }

  @override
  String get netImport => 'Import';

  @override
  String get netImportFile => 'Import a local file';

  @override
  String get netRefreshAll => 'Refresh all';

  @override
  String get netDefaultInterval => 'Default refresh interval';

  @override
  String get netLocal => 'Local';

  @override
  String netNodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nodes',
      one: '1 node',
    );
    return '$_temp0';
  }

  @override
  String get netNodesOnly => 'Nodes only';

  @override
  String netSkipped(int count) {
    return '$count skipped';
  }

  @override
  String get netDragHint => 'Drag to reorder or press Alt + ↑ / ↓';

  @override
  String get netImportedAt => 'Imported';

  @override
  String get netUpdatedAt => 'Updated';

  @override
  String get netAutoRefresh => 'Auto-refresh';

  @override
  String get netManageNodes => 'Manage nodes';

  @override
  String get netExpired => 'Expired';

  @override
  String get netExpires => 'Expires';

  @override
  String get netImportLocal => 'Import local profile';

  @override
  String get netImportHint =>
      'Only the file contents are imported. The file path is not saved and updates are manual.';

  @override
  String get netTraffic => 'Network traffic';

  @override
  String get netTrafficError => 'Traffic unavailable';

  @override
  String get netDownloaded => 'Downloaded';

  @override
  String get netUploaded => 'Uploaded';

  @override
  String get netMemory => 'Memory';

  @override
  String get netDisconnectTitle => 'Disconnect all connections?';

  @override
  String get netDisconnectWarning =>
      'This will interrupt playback and other active requests.';

  @override
  String get netDisconnectConfirm => 'Disconnect all';

  @override
  String get netAllServices => 'All services';

  @override
  String get netThirdParty => 'Third-party services';

  @override
  String get netActiveConnections => 'Active connections';

  @override
  String get netSearchConnections => 'Search sites, rules or routes';

  @override
  String get netDisconnectAll => 'Disconnect all';

  @override
  String get netDisconnectError =>
      'Some connections could not be closed. Try again.';

  @override
  String get netConnectionsError => 'Connections unavailable';

  @override
  String get netConnectionsEmpty => 'No matching connections';

  @override
  String get netDisconnect => 'Disconnect';

  @override
  String get netExported => 'Exported';

  @override
  String get netActionFailed => 'Operation failed. Try again.';

  @override
  String get netLiveLogs => 'Live logs';

  @override
  String get netSearchLogs => 'Search logs';

  @override
  String get netAllLevels => 'All levels';

  @override
  String get netResume => 'Resume';

  @override
  String get netNewest => 'Newest first';

  @override
  String get netOldest => 'Oldest first';

  @override
  String get netExport => 'Export';

  @override
  String get netLogHint =>
      'Logs are recorded while this page is open. Copied or exported results may include domain names and IP addresses.';

  @override
  String get netLogsDisabled => 'Logging is disabled in Advanced settings.';

  @override
  String get netLogsOffline => 'Log stream disconnected';

  @override
  String get netLogsEmpty => 'No matching logs';

  @override
  String get netCoreTimeout =>
      'The network connection took too long to start. Try again or change how you connect.';

  @override
  String get netGeoRequired =>
      'Couldn’t load location data. Update it in Advanced or reinstall Seal Player.';

  @override
  String get netRuleRejected =>
      'The policy rejected the test URL. Change the URL or policy and retry.';

  @override
  String get netRuleProbe =>
      'The test address is unreachable with these rules. Check your connection or change the address.';

  @override
  String get netStaleSelection =>
      'A selection in use is no longer available. Refresh in Subscriptions to review the reset.';

  @override
  String get netManualSelect => 'Manual';

  @override
  String get netAutoTest => 'Auto test';

  @override
  String get netFallback => 'Fallback';

  @override
  String get netBalance => 'Load balance';

  @override
  String netRulesEnabled(int rules) {
    String _temp0 = intl.Intl.pluralLogic(
      rules,
      locale: localeName,
      other: '$rules subscription rules enabled',
      one: '1 subscription rule enabled',
    );
    return '$_temp0';
  }

  @override
  String netGlobalProxy(Object selected) {
    return 'Global proxy · $selected';
  }

  @override
  String get netRule => 'Rule';

  @override
  String get netGlobal => 'Global';

  @override
  String get netGlobalOnly =>
      'No usable rules in this subscription. Only Global mode is available.';

  @override
  String get netSearchNodes => 'Search groups or nodes';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get netFeedOrder => 'Subscription order';

  @override
  String get netSortName => 'Sort by name';

  @override
  String get netSortLatency => 'Sort by latency';

  @override
  String get netTestAll => 'Test all';

  @override
  String get netExpandAll => 'Expand all';

  @override
  String get netCollapseAll => 'Collapse all';

  @override
  String netTesting(int remaining) {
    return 'Testing · $remaining remaining';
  }

  @override
  String get netCurrentGlobal => 'Current global proxy';

  @override
  String get netSetGlobal => 'Set as global proxy';

  @override
  String netTestGroup(Object title) {
    return 'Test group · $title';
  }

  @override
  String netShowMore(int remaining) {
    return 'Show more ($remaining remaining)';
  }

  @override
  String get netUdpHint => 'UDP reported by subscription';

  @override
  String get netTestFailed => 'Failed';

  @override
  String get netTestUrl => 'Test URL (HTTPS)';

  @override
  String get netTestTimeout => 'Timeout (1000–30000 ms)';

  @override
  String get netRulesUnsupported =>
      'Unsupported policy. Only nodes were imported.';

  @override
  String get netNoRules => 'This subscription has no usable rules.';

  @override
  String get netRulesOff => 'Inactive · Global mode';

  @override
  String get netRulesUnused =>
      'Rule mode is selected. No services use the built-in proxy.';

  @override
  String get netRulesActive =>
      'Active · Applies only to requests using the built-in proxy';

  @override
  String get netRulesHint =>
      'Change the default route and app routing in Overview.';

  @override
  String get netGoOverview => 'Go to Overview';

  @override
  String get netFeedRules => 'Subscription rules';

  @override
  String netRulesSummary(int count, int sets) {
    return 'Rules: $count · Rule sets: $sets';
  }

  @override
  String get netProxyMode => 'Proxy mode';

  @override
  String netMatchHint(Object selected) {
    return 'The first matching rule wins. Unmatched requests use the global proxy $selected.';
  }

  @override
  String get previousPage => 'Previous page';

  @override
  String get nextPage => 'Next page';

  @override
  String get netSearchRules => 'Search type, value or target';

  @override
  String get netRulesEmpty => 'No matching rules.';

  @override
  String get netAllRequests => 'All requests';

  @override
  String get netCheckFailed => 'Failed';

  @override
  String get netByRules => 'Subscription rules';

  @override
  String get netActiveFeed => 'Active subscription';

  @override
  String get netNoQuota => 'Quota unavailable';

  @override
  String get netRuleMode => 'Rule mode';

  @override
  String get netNodeOrGroup => 'Global node or group';

  @override
  String get netSwitchProxy => 'Proxies';

  @override
  String get netChecks => 'Network checks';

  @override
  String get netChecksHint =>
      'Tests use the route for third-party services. IP lookup contacts api.ipify.org.';

  @override
  String get netServiceOffline =>
      'The network service is offline. Start it again to change your connection settings.';

  @override
  String get netRetryService => 'Retry network startup';

  @override
  String get netCore => 'Network service';

  @override
  String get netStarted => 'Started';

  @override
  String get netOverview => 'Overview';

  @override
  String get netProxies => 'Proxies';

  @override
  String get netSubscriptions => 'Subscriptions';

  @override
  String get netConnections => 'Connections';

  @override
  String get netRules => 'Rules';

  @override
  String get netAdvanced => 'Advanced';

  @override
  String get netWindowsWarning =>
      'Seal Player cannot use the Windows proxy settings. Only requests that follow the system proxy are blocked.';

  @override
  String get netGeoRecovery =>
      'Location data is missing or damaged. Choose “Change connection” and then “Confirm and connect” to temporarily disable rules and keep your nodes.';

  @override
  String get netDisableRules =>
      'Location data is missing or damaged. Confirm to pause the rules and keep your subscription and selected node.';

  @override
  String get netDeactivateHint =>
      'Deactivate the subscription and keep the list. Servers using the built-in proxy will wait for reactivation.';

  @override
  String get startupReading => 'Reading local data…';

  @override
  String get startupFailed =>
      'Cannot read local data or sign-in information. Check disk space and permissions, then retry.';

  @override
  String get roomRequest => 'Playback request';

  @override
  String get roomReconnecting => 'Reconnecting';

  @override
  String get roomSyncProblem => 'Sync problem · View details';

  @override
  String get roomSent => 'Request sent';

  @override
  String get roomWaiting => 'Waiting for others';

  @override
  String get roomLabel => 'Room';

  @override
  String netGroupSummary(int nodes, int groups) {
    String _temp0 = intl.Intl.pluralLogic(
      nodes,
      locale: localeName,
      other: '$nodes nodes',
      one: '1 node',
    );
    String _temp1 = intl.Intl.pluralLogic(
      groups,
      locale: localeName,
      other: '$groups groups',
      one: '1 group',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String netRuleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rules',
      one: '1 rule',
    );
    return '$_temp0';
  }

  @override
  String get roomLoginComplete =>
      'Return to Seal Player to check your sign-in.';

  @override
  String get roomLoginInvalid =>
      'This link is invalid. Return to Seal Player and sign in again.';

  @override
  String get roomSignInToJoin =>
      'You can paste an invitation link here before signing in. Sign in to join the room.';

  @override
  String get roomIgnore => 'Ignore';

  @override
  String get roomCopyFailed =>
      'Could not copy the room code. Select it and copy it manually.';

  @override
  String get playerPosition => 'Playback position';

  @override
  String get roomMainConnection => 'Live updates';

  @override
  String get roomBackupConnection => 'Periodic updates';

  @override
  String get netDebug => 'Debug';

  @override
  String get netInfo => 'Info';

  @override
  String get netWarning => 'Warning';

  @override
  String get netLogError => 'Error';

  @override
  String get detailYes => 'Yes';

  @override
  String get detailNo => 'No';

  @override
  String get episodeInvalid => 'Enter a valid episode number.';

  @override
  String unwatchedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unwatched items',
      one: '1 unwatched item',
    );
    return '$_temp0';
  }

  @override
  String get roomJoinTab => 'Join';

  @override
  String get roomCreateTab => 'Create';

  @override
  String get roomEmptyChoice => 'Start with an empty room';

  @override
  String get roomCreateEmpty => 'Create room';

  @override
  String get roomSignedIn => 'Signed in';

  @override
  String get roomSignedOut => 'Signed out';

  @override
  String get roomAuthorizing => 'Finish signing in with your browser…';

  @override
  String get roomConnecting => 'Connecting to the room…';

  @override
  String get roomEntryPolicy => 'How people join';

  @override
  String get roomEntryCode => 'Room code';

  @override
  String get roomEntryPassword => 'Room code and password';

  @override
  String get roomEntryApproval => 'Approval required';

  @override
  String get roomEntryInvite => 'One-time invitation only';

  @override
  String roomEntryWarning(String method) {
    return 'Switching to “$method” will cancel all pending requests and invitations.';
  }

  @override
  String get roomEntrySave => 'Confirm change';

  @override
  String get roomLocked => 'Room locked';

  @override
  String get roomUnlocked => 'Room unlocked';

  @override
  String get roomAdminLocked =>
      'The site administrator has locked the room. New members cannot join.';

  @override
  String get roomRequests => 'Join requests';

  @override
  String get roomRequestsEmpty => 'No pending requests.';

  @override
  String roomRequestNumber(String device, String number) {
    return '$device · Request $number';
  }

  @override
  String get roomApprove => 'Approve';

  @override
  String get roomReject => 'Decline';

  @override
  String get roomRequestExpired =>
      'This request has expired or has already been handled.';

  @override
  String get roomCreateInvite => 'Create and copy invitation link';

  @override
  String get roomInviteExpiry =>
      'Each link works once and expires in 10 minutes.';

  @override
  String get roomRefreshRequests => 'Refresh requests';

  @override
  String get roomCopyRetry => 'Could not copy. Try again.';

  @override
  String roomDeviceCount(int online, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Room devices · $online of $total online',
      one: 'Room device · $online online',
    );
    return '$_temp0';
  }

  @override
  String get roomRemoveMember => 'Remove from room';

  @override
  String roomRemovePrompt(String device) {
    return 'Remove the member using $device? All their devices will leave the room.';
  }

  @override
  String get roomSettingsChanged =>
      'Room settings changed. Check them and try again.';

  @override
  String get roomPasswordRequired => 'Set a room password';

  @override
  String get roomWaitingDecision => 'Waiting for approval';

  @override
  String get roomNotSynced => 'Playback is not synced to the room yet.';

  @override
  String get netSwitchTitle => 'Network switch';

  @override
  String get netProxyShort => 'Proxy';

  @override
  String get netSystemShort => 'System';

  @override
  String get netOpenFull => 'Open network settings';

  @override
  String get netSwitching => 'Switching and checking the connection…';

  @override
  String netReadyVersion(String version) {
    return 'Network service $version is running';
  }

  @override
  String get netPing => 'Latency';

  @override
  String get netMeasuring => 'Testing…';

  @override
  String get netTimedOut => 'Timed out';

  @override
  String get netRate => 'Live speed';

  @override
  String netServerSpecific(String server, String mode) {
    return '“$server” uses $mode independently of the default.';
  }

  @override
  String netEmbySpecific(String mode) {
    return 'Emby uses $mode independently of the default.';
  }

  @override
  String get netFollow => 'Use default';

  @override
  String get netGoFeeds => 'Manage subscriptions';

  @override
  String get netUseFeedNow => 'Enable and switch to proxy';

  @override
  String get netPlayerFeeds => 'Add a subscription in Settings under Network.';

  @override
  String netWindowsAddress(String address) {
    return 'System proxy · $address';
  }

  @override
  String netBypassCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rules bypass the proxy.',
      one: '1 rule bypasses the proxy.',
    );
    return '$_temp0';
  }

  @override
  String get netLocalBypass => 'Local addresses connect directly';

  @override
  String get netWindowsHint =>
      'Use the same fixed proxy for HTTP and HTTPS. Automatic detection and setup scripts are unavailable here.';

  @override
  String get netRecheck => 'Check again';

  @override
  String get netWindowsSettings => 'Open Windows proxy settings';

  @override
  String get netIpv6 => 'Allow IPv6 connections';

  @override
  String netDelayMs(String delay) {
    return '$delay ms';
  }

  @override
  String roomLive(String code) {
    return 'Watching together · Room $code';
  }

  @override
  String get roomPasswordTooLong =>
      'That password is too long. Try a shorter one.';

  @override
  String netUdpBadge(String protocol) {
    return '$protocol · UDP';
  }

  @override
  String get netWindowsOff => 'System proxy is off';

  @override
  String get netWindowsPending =>
      'Windows proxy settings changed. Seal Player will reconnect after playback ends.';

  @override
  String get netWindowsUnavailable => 'Windows proxy settings are unavailable.';

  @override
  String get settingsStartup => 'Open at startup';

  @override
  String get libraryRemember => 'Remember the last tab in each library';

  @override
  String get libraryHideViews => 'Hide libraries';

  @override
  String get libraryHideResume => 'Hide Continue watching';

  @override
  String get libraryHideHero => 'Hide daily picks';

  @override
  String get libraryDetail => 'Details';

  @override
  String get libraryTitle => 'Title style';

  @override
  String get libraryLogo => 'Prefer logo';

  @override
  String get libraryText => 'Text only';

  @override
  String get libraryBackdrop => 'Episode backdrop';

  @override
  String get libraryEpisode => 'Prefer episode artwork';

  @override
  String get librarySeries => 'Prefer series artwork';

  @override
  String get libraryChapters => 'Show chapters';

  @override
  String get libraryArtwork => 'Posters and images';

  @override
  String get libraryRating => 'Show ratings';

  @override
  String get libraryHideCount => 'Hide unwatched episode counts';

  @override
  String get libraryQuality => 'Image quality';

  @override
  String get qualityLow => 'Low';

  @override
  String get qualityMedium => 'Medium';

  @override
  String get qualityHigh => 'High';

  @override
  String get qualityOriginal => 'Original';

  @override
  String get searchSpecs => 'Show video formats in search results';

  @override
  String get searchSpecsHint =>
      'Show labels such as resolution, HDR or Dolby Vision when available.';

  @override
  String get searchKeep => 'Save recent searches';

  @override
  String get recentSearches => 'Recent searches';

  @override
  String get cacheFirst => 'Show saved lists while loading';

  @override
  String get cacheFirstHint =>
      'Display saved results while checking for updates.';

  @override
  String get cacheData => 'List data';

  @override
  String get cacheImages => 'Images';

  @override
  String get cacheDataDays => 'Keep list data for';

  @override
  String get cacheImageDays => 'Keep images for';

  @override
  String cacheDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get cacheForever => 'Forever';

  @override
  String get cacheFailed => 'Couldn’t access the cache. Try again later.';

  @override
  String get settingsAboutPlayer => 'About Seal Player';

  @override
  String get settingsOperations => 'Controls and screenshots';

  @override
  String get settingsPlayCache => 'Playback cache';

  @override
  String get settingsWatchSync => 'Watch history sync';

  @override
  String get settingsNavOperations => 'Controls & shots';

  @override
  String get settingsNavWatchSync => 'History sync';

  @override
  String get settingsNavBackup => 'Backup';

  @override
  String get settingsNavPlayback => 'Playback';

  @override
  String get settingsNavPlayCache => 'Cache';

  @override
  String get settingsNavAbout => 'Seal Player';

  @override
  String get settingsSeek => 'Seeking';

  @override
  String get settingsForward => 'Skip forward by';

  @override
  String get settingsRewind => 'Skip back by';

  @override
  String get settingsHoldRate => 'Speed while holding the right arrow';

  @override
  String get settingsAutoplay => 'Play the next episode automatically';

  @override
  String get settingsCountdown => 'Next episode countdown';

  @override
  String get settingsVolume => 'Volume';

  @override
  String get settingsVolumeMax => 'Maximum volume';

  @override
  String get settingsVolumeStep => 'Volume change per scroll or key press';

  @override
  String settingsSeconds(int value) {
    return '$value s';
  }

  @override
  String get settingsCacheMB => 'Maximum memory buffer';

  @override
  String get settingsCacheSecs => 'Maximum buffer duration';

  @override
  String settingsTraktEnabled(String service) {
    return 'Sync to $service';
  }

  @override
  String get settingsWatchedAt => 'Mark as watched at';

  @override
  String get settingsVideo => 'Video';

  @override
  String get settingsDecode => 'Video decoding';

  @override
  String get decodeSafe => 'Automatic (hardware first)';

  @override
  String get decodeHardware => 'Use hardware decoding';

  @override
  String get decodeCopy => 'Hardware (copy-back)';

  @override
  String get decodeSoftware => 'Software only';

  @override
  String get decodeHint =>
      'If the picture is distorted or black, try copy-back or software decoding.';

  @override
  String get settingsRenderer => 'Video output';

  @override
  String get renderModern => 'Modern';

  @override
  String get renderCompatibility => 'Compatibility';

  @override
  String get settingsHDR => 'Pass HDR through to the display';

  @override
  String get settingsHDRHint =>
      'Turn on HDR in Windows first if your display supports it.';

  @override
  String get settingsStereo => 'Force stereo output';

  @override
  String get settingsStereoHint =>
      'Mix surround sound into left and right channels. Audio passthrough pauses while this is on.';

  @override
  String get settingsFullscreen => 'Start playback in full screen';

  @override
  String get settingsVersions => 'Preferred versions';

  @override
  String get settingsVersionsHint =>
      'Enter one keyword per line, in order of preference. Use /…/ for a regular expression. Manual selections take priority. If nothing matches, the default version plays.';

  @override
  String get settingsSecond => 'Choose a second subtitle on the details page';

  @override
  String get settingsSecondLanguage => 'Preferred second subtitle language';

  @override
  String get settingsSkipButton => 'Show skip button';

  @override
  String get settingsSkipAuto => 'Skip automatically';

  @override
  String get settingsMarkers => 'Show chapter marks on the timeline';

  @override
  String get settingsFast => 'Use faster, lower-quality decoding';

  @override
  String get settingsFastHint =>
      'Reduce decoding work if your computer struggles with playback.';

  @override
  String get settingsStretch => 'Stretch image subtitles to fit the screen';

  @override
  String get settingsStretchHint =>
      'Resize image subtitles along with the video.';

  @override
  String get settingsPlayerLog => 'Record detailed player logs';

  @override
  String get settingsPlayerLogHint =>
      'Turn this on to troubleshoot playback. Details go to the app’s log folder starting with the next playback.';

  @override
  String get settingsOpenLogs => 'Open log folder';

  @override
  String get settingsSubPreview => 'Stars reflect on the water';

  @override
  String get settingsAss => 'Override ASS / SSA styling';

  @override
  String get assOriginal => 'Keep original style';

  @override
  String get assScale => 'Scale only';

  @override
  String get assStyle => 'Override style';

  @override
  String get assForce => 'Force override';

  @override
  String get assPlain => 'Remove effects';

  @override
  String get settingsOnlineLanguage => 'Default search language';

  @override
  String get danmakuAppearance => 'Appearance';

  @override
  String get danmakuLayout => 'Lines and spacing';

  @override
  String get danmakuMaxScroll => 'Maximum scrolling lines';

  @override
  String get danmakuMaxTop => 'Maximum lines at the top';

  @override
  String get danmakuMaxBottom => 'Maximum lines at the bottom';

  @override
  String get danmakuSpacing => 'Line spacing';

  @override
  String get danmakuSyncSpeed => 'Match comment speed to playback speed';

  @override
  String get danmakuBadRegex =>
      'Some regular expressions were skipped. Check the text between the slashes.';

  @override
  String get danmakuMatchSettings => 'Matching';

  @override
  String get danmakuRemember => 'Remember manual matches';

  @override
  String get danmakuForget => 'Clear saved matches';

  @override
  String get danmakuForgot => 'Saved matches cleared.';

  @override
  String get danmakuForgetFailed => 'Couldn’t clear matches. Try again.';

  @override
  String get danmakuConvert => 'Chinese text conversion';

  @override
  String get danmakuUnchanged => 'Keep original';

  @override
  String get danmakuSimplified => 'Simplified Chinese';

  @override
  String get danmakuTraditional => 'Traditional Chinese';

  @override
  String get danmakuSources => 'Danmaku sources';

  @override
  String get danmakuSourcesHint =>
      'Enabled sources are tried from top to bottom. Use a dandanplay-compatible service. Only the default source uses your keys.';

  @override
  String get danmakuSourceAddress => 'Service address';

  @override
  String get danmakuDefaultSource => 'dandanplay (default)';

  @override
  String get danmakuRestoreSource => 'Add default source';

  @override
  String get danmakuSourceDuplicate => 'This address is already on the list.';

  @override
  String get danmakuSourceInvalid =>
      'Enter the full HTTP or HTTPS address. Remove any sign-in details and everything from the first ? or # onward.';

  @override
  String get danmakuNoSources => 'Enable a source in Settings > Danmaku first.';

  @override
  String get danmakuMoveUp => 'Move up';

  @override
  String get danmakuMoveDown => 'Move down';

  @override
  String get danmakuCredentials => 'dandanplay credentials';

  @override
  String get languageSimplifiedChinese => 'Simplified Chinese';

  @override
  String get languageTraditionalChinese => 'Traditional Chinese';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageJapanese => 'Japanese';

  @override
  String get languageKorean => 'Korean';

  @override
  String get settingsOnlineLanguageHint =>
      'OpenSubtitles searches in this language. ASSRT shows results in all languages.';

  @override
  String get syncRegistrationPending =>
      'Temporarily unavailable while app registration is pending.';

  @override
  String get settingsAdapter => 'D3D11 graphics adapter';

  @override
  String get settingsRememberZoom => 'Remember video zoom';

  @override
  String get videoZoom => 'Zoom and aspect ratio';

  @override
  String get videoFit => 'Fit to window';

  @override
  String get videoFill => 'Fill and crop';

  @override
  String get videoStretch => 'Stretch to fill';

  @override
  String get diskCacheLimit => 'Maximum disk cache size (GB)';

  @override
  String get diskCacheDir => 'Disk cache folder';

  @override
  String get diskCacheHint =>
      'Set to 0 to turn off. Buffer large videos on disk for smoother playback and rewinding. Temporary files are removed after playback and cannot be watched offline.';

  @override
  String get diskCacheUsed => 'Disk cache in use';

  @override
  String get diskCacheClear => 'Clear disk cache';

  @override
  String get diskCacheBusy => 'Files in use were skipped.';

  @override
  String get settingsSeekPreview => 'Seek bar previews';

  @override
  String get settingsSeekPreviewHint =>
      'Preview frames while hovering or dragging. Your Emby server needs to generate thumbnails first.';

  @override
  String get danmakuExact => 'Match by file content';

  @override
  String get danmakuExactHint =>
      'Read the first 16 MB of the video to identify the series and episode. If no match is found, search by title.';

  @override
  String get danmakuHeat => 'Show comment activity on the seek bar';

  @override
  String get settingsPreloadNext => 'Preload the next episode';

  @override
  String get preloadNextHint =>
      'Prepare the next episode near the end of playback so it starts sooner.';

  @override
  String get desktopShortcut => 'Create a desktop shortcut';

  @override
  String get createShortcut => 'Create shortcut';

  @override
  String get shortcutCreated => 'The Seal Player shortcut is on your desktop.';

  @override
  String get shortcutFailed => 'Couldn’t create the desktop shortcut.';

  @override
  String get oauthAccepted => 'Authorized';

  @override
  String get oauthDenied => 'Declined';

  @override
  String get oauthFailed => 'Authorization failed';

  @override
  String get oauthReceived => 'Authorization received';

  @override
  String get oauthCancelled => 'You declined access';

  @override
  String get oauthInvalid => 'We couldn’t finish authorization';

  @override
  String get oauthRetry =>
      'To connect this service, return to Seal Player and try again.';

  @override
  String get oauthClose => 'You can close this tab now.';

  @override
  String get settingsFolderError =>
      'Couldn’t open this folder. Check the path and your access permissions.';

  @override
  String get settingsUnsaved => 'Unsaved changes';

  @override
  String get settingsSaved => 'Saved';

  @override
  String get settingsSaveError => 'Couldn’t save. Please try again.';

  @override
  String get searchClearHistory => 'Clear history';

  @override
  String get searchRemoveHistory => 'Remove this search';

  @override
  String get searchInProgress => 'Searching';

  @override
  String get offlineCloseTitle => 'Downloads in progress';

  @override
  String get offlineCloseBody =>
      'Keep downloading in the background or pause downloads and quit?';

  @override
  String get offlineTray => 'Keep downloading in the tray';

  @override
  String get offlineExit => 'Pause downloads and quit';

  @override
  String get offlineHidden =>
      'Downloads will continue in the background. Click the tray icon to return.';

  @override
  String get offlineCompleted => 'Download complete';

  @override
  String get offlineAllCompleted => 'All downloads complete';

  @override
  String get offlineDirectory => 'Download folder';

  @override
  String get offlineDirectoryHint =>
      'Only new downloads use this folder. Existing downloads play from their original location.';

  @override
  String get offlineSlots => 'Simultaneous downloads';

  @override
  String get offlineSlotsHint =>
      'The default of one download at a time helps avoid server speed limits.';

  @override
  String get offlineLimit => 'Limit download speed';

  @override
  String get offlineRate => 'Total download speed limit (MB/s)';

  @override
  String get offlineDefaultSubtitles =>
      'Download external subtitles by default';

  @override
  String get offlineCloseAction => 'When closing the window during a download';

  @override
  String get offlineStart => 'Start download';

  @override
  String get offlineChooseVersion =>
      'Choose a version (matches your selection on the details page)';

  @override
  String get offlineResources => 'Offline extras';

  @override
  String get offlineSubtitles => 'Include external subtitles';

  @override
  String get offlineArtwork => 'Save cover art, backdrops and chapter markers';

  @override
  String offlineSaveTo(Object path) {
    return 'Save to: $path';
  }

  @override
  String offlineSpaceLeft(Object size) {
    return '$size free';
  }

  @override
  String get offlineBatch => 'Download episodes';

  @override
  String get offlineSeason => 'Download season';

  @override
  String get offlineUnwatched => 'Select unwatched';

  @override
  String get offlineSelectSeason => 'Select available';

  @override
  String get offlineClear => 'Clear';

  @override
  String get offlineEpisodeSaved => 'Downloaded';

  @override
  String offlineEpisodeProgress(Object percent) {
    return '$percent% watched';
  }

  @override
  String get offlineVersionPolicy => 'Use preferred playback versions';

  @override
  String offlineSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes selected',
      one: '1 episode selected',
    );
    return '$_temp0';
  }

  @override
  String offlineEstimate(Object size) {
    return 'about $size';
  }

  @override
  String get offlineAddToQueue => 'Add to queue';

  @override
  String get offlineLoadFailed => 'Can’t load video details. Try again.';

  @override
  String get offlineNoEpisodes => 'No episodes available for download.';

  @override
  String get offlineLongPath => 'Choose a folder with a shorter path.';

  @override
  String get offlineCenter => 'Offline center';

  @override
  String get offlineOpen => 'Open offline center (manage downloads)';

  @override
  String get offlineAvailable => 'Available offline';

  @override
  String get offlineSettings => 'Download settings';

  @override
  String get offlineOpenFolder => 'Open downloads folder';

  @override
  String offlineStorage(Object size) {
    return 'Downloads use $size';
  }

  @override
  String offlineSummary(int titles, int files) {
    String _temp0 = intl.Intl.pluralLogic(
      titles,
      locale: localeName,
      other: '$titles titles',
      one: '1 title',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files files',
      one: '1 file',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get offlineClearFilters => 'Clear filters';

  @override
  String get offlineShowHidden => 'Show hidden media (offline downloads only)';

  @override
  String get offlineHideHidden => 'Hide private media (offline downloads only)';

  @override
  String offlineQueueHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Up to $count simultaneous downloads',
      one: 'One download at a time',
    );
    return '$_temp0 · Downloads resume after proxy changes';
  }

  @override
  String get offlineLocalPlay => 'Play offline';

  @override
  String get offlineContinue => 'Resume';

  @override
  String offlineFrom(Object server) {
    return 'From $server';
  }

  @override
  String offlineAudio(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count audio tracks',
      one: '1 audio track',
    );
    return '$_temp0';
  }

  @override
  String offlineSeries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes offline',
      one: '1 episode offline',
    );
    return 'Series · $_temp0';
  }

  @override
  String offlineWatchedTo(Object time) {
    return 'Watched to $time';
  }

  @override
  String get offlineWatched => 'Watched';

  @override
  String get offlineManageSeries => 'Expand to play and manage episodes';

  @override
  String get offlineExpand => 'Expand';

  @override
  String get offlineCollapse => 'Collapse';

  @override
  String get offlineDownloads => 'Downloads';

  @override
  String get offlinePlay => 'Play offline';

  @override
  String get offlineRecent => 'Recent downloads (available offline)';

  @override
  String offlineRunning(int count) {
    return 'Downloading ($count)';
  }

  @override
  String offlineTimeLeft(Object duration) {
    return 'About $duration left';
  }

  @override
  String offlineMinutesSeconds(int minutes, int seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String get offlineWaiting => 'Waiting in queue';

  @override
  String offlineQueuePosition(int position) {
    return 'Queued #$position';
  }

  @override
  String offlineSubtitleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count external subtitles',
      one: '1 external subtitle',
    );
    return '$_temp0';
  }

  @override
  String offlineDriveFree(Object drive, Object size) {
    return '$size free on $drive:';
  }

  @override
  String offlineDiskFree(Object size) {
    return '$size free';
  }

  @override
  String get offlineEmptyHint =>
      'Download a movie or episode from its details page to watch offline. Progress syncs when you reconnect.';

  @override
  String offlineTasks(int count) {
    return 'Downloads ($count)';
  }

  @override
  String get offlineDone => 'Downloaded';

  @override
  String get offlineActive => 'Downloading';

  @override
  String get offlineQueued => 'Queued';

  @override
  String get offlinePaused => 'Paused';

  @override
  String get offlineConnecting => 'Reconnecting';

  @override
  String get offlineVerifying => 'Checking file';

  @override
  String get offlineFailed => 'Download failed';

  @override
  String get offlineMissing => 'Local file missing';

  @override
  String get offlineRemove => 'Remove entry';

  @override
  String get offlineCancel => 'Cancel download';

  @override
  String get offlineDelete => 'Delete local files';

  @override
  String get offlineConfirmDelete =>
      'Delete this video’s local files and download entry?';

  @override
  String get offlineConfirmCancel =>
      'Canceling will delete the partial download.';

  @override
  String get offlinePause => 'Pause download';

  @override
  String get offlineResume => 'Resume download';

  @override
  String get offlinePauseAll => 'Pause all';

  @override
  String get offlineResumeAll => 'Resume all';

  @override
  String get offlineEmpty => 'No offline videos yet';

  @override
  String get offlineNoTasks => 'No downloads in progress';

  @override
  String get offlineSearch => 'Search downloads';

  @override
  String get offlineAll => 'All servers';

  @override
  String get offlineNoResults => 'No matching videos';

  @override
  String get offlinePending => 'Sync pending';

  @override
  String get offlineSynced => 'Progress synced';

  @override
  String get offlineSync => 'Sync progress now';

  @override
  String get offlineUsed => 'Used locally';

  @override
  String get offlineFree => 'Free space';

  @override
  String get offlineSpace =>
      'Free up space or choose another folder. Keep at least 512 MB free.';

  @override
  String get offlineFat =>
      'This drive can’t store files of 4 GB or larger. Choose another drive.';

  @override
  String get offlineDisk =>
      'Can’t access the download folder. Check the drive and folder permissions.';

  @override
  String get offlineUnsupported =>
      'Live TV and HLS-only streams can’t be downloaded for offline viewing yet.';

  @override
  String get offlineInvalid =>
      'The file can’t be played. Try again or choose another version.';

  @override
  String get offlineSizeError =>
      'The file size differs from the expected size. Try again.';

  @override
  String get offlineNetwork =>
      'Connection interrupted. Check your network and try again.';

  @override
  String get offlineSource =>
      'This version is unavailable. Check the server or choose another version.';

  @override
  String get offlineBusy => 'Stop playback before deleting this video.';

  @override
  String get offlineUnknown => 'Unknown';

  @override
  String get offlineEnter => 'Continue offline';

  @override
  String get offlinePlaybackError =>
      'Can’t play this local file. Check your download folder or download it again.';

  @override
  String get trayHidden =>
      'Seal Player is in the system tray. Click its icon to reopen the window.';

  @override
  String get navDiscover => 'Discover';

  @override
  String get seerrMovies => 'Movies';

  @override
  String get seerrTv => 'TV Shows';

  @override
  String get seerrRequests => 'Requests';

  @override
  String get seerrMovie => 'Movie';

  @override
  String get seerrWatch => 'Watch';

  @override
  String get seerrLoadFailed =>
      'Couldn’t load this right now. Try again later.';

  @override
  String get seerrAvailable => 'Available';

  @override
  String get seerrPartial => 'Partially available';

  @override
  String get seerrProcessing => 'Processing';

  @override
  String get seerrPending => 'Pending';

  @override
  String get seerrFailed => 'Failed';

  @override
  String get seerrDeclined => 'Declined';

  @override
  String get seerrRequest => 'Request';

  @override
  String get seerrRequest4k => 'Request 4K';

  @override
  String get seerrSearchHint => 'Search movies and TV shows...';

  @override
  String get seerrSetup => 'Set up Seerr to start exploring';

  @override
  String seerrSetupHint(Object name) {
    return 'Add a Seerr address for $name to discover titles, make requests and track approvals with your Emby account.';
  }

  @override
  String get seerrEditServer => 'Open server settings';

  @override
  String get seerrVerify => 'Verify your Emby account';

  @override
  String get seerrVerifyHint =>
      'Enter your Emby password to sign in to Seerr. It will be encrypted on this PC for automatic sign-in.';

  @override
  String get seerrVerifyAction => 'Verify and sign in';

  @override
  String get seerrVerifyRejected =>
      'Couldn’t sign in to Seerr. Check your username and password.';

  @override
  String get seerrConnectionHint =>
      'Check your Seerr address and network connection.';

  @override
  String get discoverSearchScope => 'Discover';

  @override
  String get seerrConnected => 'Connected';

  @override
  String get seerrModerator => 'Can approve requests';

  @override
  String get seerrRecentMedia => 'Recently added';

  @override
  String get seerrRecentRequests => 'Recent requests';

  @override
  String get seerrSeeRequests => 'View all requests';

  @override
  String get seerrTrending => 'Trending';

  @override
  String get seerrPopularMovies => 'Popular movies';

  @override
  String get seerrUpcomingMovies => 'Upcoming movies';

  @override
  String get seerrPopularShows => 'Popular TV shows';

  @override
  String get seerrUpcomingShows => 'Upcoming TV shows';

  @override
  String get seerrMore => 'View details';

  @override
  String get seerrNoTitles => 'No titles found';

  @override
  String get seerrTryFilters => 'Try another genre.';

  @override
  String get seerrTryQuery => 'Try another title or a shorter search.';

  @override
  String seerrSearchTitle(Object term) {
    return 'Search results for “$term”';
  }

  @override
  String get seerrSortPopularity => 'Most popular';

  @override
  String get seerrSortRating => 'Top rated';

  @override
  String get seerrSortNew => 'Newest first';

  @override
  String get seerrSortOld => 'Oldest first';

  @override
  String get seerrBackPage => 'Previous page';

  @override
  String get seerrNextPage => 'Next page';

  @override
  String get seerrWatchNotFound =>
      'This title isn’t available to your account. Check your library or access permissions.';

  @override
  String get seerrWatchFound =>
      'The original link expired. Found this title in your library.';

  @override
  String get seerrRequestEmpty => 'No requests yet';

  @override
  String get seerrRequestEmptyHint =>
      'Choose a movie or TV show to make a request.';

  @override
  String get seerrConfigTitle => 'Seerr address (optional)';

  @override
  String get seerrConfigAccount => 'Sign in with the current Emby account';

  @override
  String get seerrConfigExample => 'e.g. https://seerr.example.com';

  @override
  String get seerrConfigTrust => 'Ignore certificate errors for this service';

  @override
  String get seerrConfigNetwork => 'Uses this server’s network settings';

  @override
  String get seerrConfigPrivacy =>
      'Use a trusted address. Your password is encrypted on this device for automatic sign-in to Seerr.';

  @override
  String get seerrConfigInvalid =>
      'Enter a valid Seerr address, such as https://example.com/seerr.';

  @override
  String get seerrConfigPassword =>
      'Go back and enter your Emby password to sign in to Seerr.';

  @override
  String get seerrConfigRejected =>
      'Seerr couldn’t sign you in. Check that this Emby account can access Seerr.';

  @override
  String get seerrConfigUnavailable =>
      'Couldn’t connect to Seerr. Check the address and network settings.';

  @override
  String get seerrConfigCertificate =>
      'Seerr’s certificate isn’t trusted. Check the address and certificate, then try again.';

  @override
  String get seerrConfigConnected =>
      'Signed in to Emby and Seerr. Save to stay signed in automatically.';

  @override
  String get seerrReqAllTypes => 'All types';

  @override
  String get seerrReqScopeManage => 'You can view and manage all requests';

  @override
  String get seerrReqScopeView => 'You can view all requests';

  @override
  String get seerrReqScopeMine => 'Only your requests are shown';

  @override
  String get seerrReqEmpty => 'No matching requests';

  @override
  String get seerrReqStatus => 'Status';

  @override
  String get seerrReqMine => 'You';

  @override
  String get seerrReqNoActions => 'No actions available';

  @override
  String get seerrReqApprove => 'Approve';

  @override
  String get seerrReqDecline => 'Decline';

  @override
  String get seerrReqEdit => 'Edit';

  @override
  String get seerrReqDelete => 'Delete request';

  @override
  String get seerrReqCancel => 'Cancel request';

  @override
  String get seerrReqKeep => 'Keep request';

  @override
  String get seerrReqConfirmDelete =>
      'Delete this request? This cannot be undone.';

  @override
  String get seerrReqConfirmCancel => 'Cancel this request?';

  @override
  String get seerrReqApproved => 'Request approved';

  @override
  String get seerrReqDeclined => 'Request declined';

  @override
  String get seerrReqRetried => 'Request resubmitted';

  @override
  String get seerrReqDeleted => 'Request deleted';

  @override
  String get seerrReqCancelled => 'Request cancelled';

  @override
  String get seerrReqSaved => 'Changes saved';

  @override
  String get seerrReqSavedAndApproved => 'Changes saved and request approved';

  @override
  String get seerrReqSubmitted => 'Request submitted';

  @override
  String get seerrReqActionFailed =>
      'Couldn’t update the request. Refresh the list and try again.';

  @override
  String get seerrReqSaveFailed =>
      'Couldn’t save your changes. Check your selections and try again.';

  @override
  String get seerrReqApprovalFailed =>
      'Changes saved, but approval failed. Try approving again from Requests.';

  @override
  String get seerrReqSubmitFailed =>
      'Couldn’t submit the request. Check your quota and the title’s availability, then try again.';

  @override
  String get seerrReqUnavailable =>
      'This version can’t be requested right now. Refresh to check its availability and request status.';

  @override
  String get seerrReqEditTitle => 'Edit request';

  @override
  String get seerrReqCreateMovie => 'Request movie';

  @override
  String get seerrReqCreateTv => 'Request series';

  @override
  String get seerrReqSelectSeasons => 'Select seasons to request';

  @override
  String get seerrReqSelectAll => 'Select all eligible seasons';

  @override
  String get seerrReqClear => 'Clear selection';

  @override
  String get seerrReqResolution => 'Resolution';

  @override
  String get seerrReqStandard => 'Standard';

  @override
  String get seerrReqAdvanced => 'Advanced options';

  @override
  String get seerrReqService => 'Server';

  @override
  String get seerrReqQuality => 'Quality profile';

  @override
  String get seerrReqRoot => 'Root folder';

  @override
  String get seerrReqLanguage => 'Language profile';

  @override
  String get seerrReqServicesFailed =>
      'Couldn’t load the server options. Try again.';

  @override
  String get seerrReqNoServices =>
      'No servers to choose from for this version. The default settings will be used.';

  @override
  String get seerrReqSave => 'Save changes';

  @override
  String get seerrReqSaveApprove => 'Save and approve';

  @override
  String get seerrReqSubmit => 'Submit request';

  @override
  String get seerrDetailUntitled => 'Untitled';

  @override
  String get seerrDetailRemaining => 'Request remaining seasons';

  @override
  String get seerrDetailNotRequested => 'Not requested';

  @override
  String get seerrDetailWatch4k => 'Watch in 4K in Seal Player';

  @override
  String get seerrDetailSeasons => 'Seasons and availability';

  @override
  String get seerrDetailLocked =>
      'Seasons already available or requested are locked';

  @override
  String get seerrDetailSpecials => 'Specials';

  @override
  String seerrDetailSeason(int number) {
    return 'Season $number';
  }

  @override
  String seerrDetailSeasonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seasons',
      one: '1 season',
    );
    return '$_temp0';
  }

  @override
  String seerrDetailEpisode(int number) {
    return 'Episode $number';
  }

  @override
  String get seerrDetailRecommended => 'Recommendations';

  @override
  String get seerrDetailStandard => 'Standard';

  @override
  String get seerrDetailUnavailable => 'Not in library';

  @override
  String get seerrDetailRequested => 'Requested';

  @override
  String get seerrDetailPartial => 'Partially available';

  @override
  String get seerrDetailOverview => 'Overview';

  @override
  String get seerrDetailCast => 'Cast';

  @override
  String get seerrDetailCreator => 'Creator';

  @override
  String get seerrDetailEditor => 'Editor';

  @override
  String get seerrDetailScreenplay => 'Screenplay';

  @override
  String get seerrDetailStory => 'Story';

  @override
  String get seerrDetailExecutiveProducer => 'Executive producer';

  @override
  String get seerrDetailCoProducer => 'Co-producer';

  @override
  String get seerrDetailFullCrew => 'Show full crew';

  @override
  String get seerrDetailKeywords => 'Keywords';

  @override
  String get seerrDetailOriginalTitle => 'Original title';

  @override
  String get seerrDetailReleaseStatus => 'Release status';

  @override
  String get seerrDetailAirStatus => 'Series status';

  @override
  String get seerrDetailReleaseDate => 'Release date';

  @override
  String get seerrDetailFirstAirDate => 'First air date';

  @override
  String get seerrDetailLastAirDate => 'Last air date';

  @override
  String get seerrDetailBudget => 'Budget';

  @override
  String get seerrDetailRevenue => 'Revenue';

  @override
  String get seerrDetailOriginalLanguage => 'Original language';

  @override
  String get seerrDetailCountries => 'Production countries';

  @override
  String get seerrDetailCompanies => 'Production companies';

  @override
  String get seerrDetailCollection => 'Collection';

  @override
  String get seerrDetailNetworks => 'Networks';

  @override
  String get seerrDetailStreaming => 'Streaming on';

  @override
  String get seerrDetailTotalEpisodes => 'Total episodes';

  @override
  String get seerrDetailLatestEpisode => 'Latest episode';

  @override
  String seerrDetailEpisodeRuntime(int minutes) {
    return '$minutes min per episode';
  }

  @override
  String get seerrDetailReleased => 'Released';

  @override
  String get seerrDetailReturning => 'Returning series';

  @override
  String get seerrDetailEnded => 'Ended';

  @override
  String get seerrDetailCanceled => 'Canceled';

  @override
  String get seerrDetailPlanned => 'Planned';

  @override
  String get seerrDetailInProduction => 'In production';

  @override
  String get seerrDetailPostProduction => 'Post-production';

  @override
  String get seerrDetailPilot => 'Pilot';

  @override
  String get seerrDetailRumored => 'Rumored';
}
