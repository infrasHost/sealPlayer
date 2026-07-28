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
  String get theme => 'Theme';

  @override
  String get closeToTray => 'Minimize to tray on close';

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
  String get showHero => 'Home hero';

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
  String get advanced => 'Advanced';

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
  String get holdSpeed => 'Right-button hold speed';

  @override
  String get holdSpeedDescription => 'Returns to normal speed when released';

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
  String chapterNumber(int number) {
    return 'Chapter $number';
  }
}
