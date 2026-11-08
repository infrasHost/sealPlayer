import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh')
  ];

  /// No description provided for @appName.
  ///
  /// In zh, this message translates to:
  /// **'SealPlayer'**
  String get appName;

  /// No description provided for @home.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get home;

  /// No description provided for @favoriteMovies.
  ///
  /// In zh, this message translates to:
  /// **'电影'**
  String get favoriteMovies;

  /// No description provided for @favoriteSeries.
  ///
  /// In zh, this message translates to:
  /// **'剧集'**
  String get favoriteSeries;

  /// No description provided for @favoriteEpisodes.
  ///
  /// In zh, this message translates to:
  /// **'单集'**
  String get favoriteEpisodes;

  /// No description provided for @favoriteCollections.
  ///
  /// In zh, this message translates to:
  /// **'合集'**
  String get favoriteCollections;

  /// No description provided for @favoritePeople.
  ///
  /// In zh, this message translates to:
  /// **'演职人员'**
  String get favoritePeople;

  /// No description provided for @favoriteChannels.
  ///
  /// In zh, this message translates to:
  /// **'频道'**
  String get favoriteChannels;

  /// No description provided for @favoriteVideos.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get favoriteVideos;

  /// No description provided for @favorites.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get favorites;

  /// No description provided for @aggregate.
  ///
  /// In zh, this message translates to:
  /// **'聚合视界'**
  String get aggregate;

  /// No description provided for @servers.
  ///
  /// In zh, this message translates to:
  /// **'服务器'**
  String get servers;

  /// No description provided for @addServer.
  ///
  /// In zh, this message translates to:
  /// **'添加服务器'**
  String get addServer;

  /// No description provided for @settings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settings;

  /// No description provided for @search.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get search;

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索电影、剧集、单集…'**
  String get searchHint;

  /// No description provided for @libraries.
  ///
  /// In zh, this message translates to:
  /// **'媒体库'**
  String get libraries;

  /// No description provided for @continueWatching.
  ///
  /// In zh, this message translates to:
  /// **'继续观看'**
  String get continueWatching;

  /// No description provided for @latestAdded.
  ///
  /// In zh, this message translates to:
  /// **'最新加入'**
  String get latestAdded;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @offline.
  ///
  /// In zh, this message translates to:
  /// **'离线内容'**
  String get offline;

  /// No description provided for @noContent.
  ///
  /// In zh, this message translates to:
  /// **'这里还没有内容'**
  String get noContent;

  /// No description provided for @all.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get all;

  /// No description provided for @movies.
  ///
  /// In zh, this message translates to:
  /// **'电影'**
  String get movies;

  /// No description provided for @series.
  ///
  /// In zh, this message translates to:
  /// **'剧集'**
  String get series;

  /// No description provided for @episodes.
  ///
  /// In zh, this message translates to:
  /// **'单集'**
  String get episodes;

  /// No description provided for @videos.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get videos;

  /// No description provided for @collections.
  ///
  /// In zh, this message translates to:
  /// **'合集'**
  String get collections;

  /// No description provided for @people.
  ///
  /// In zh, this message translates to:
  /// **'演职人员'**
  String get people;

  /// No description provided for @play.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get play;

  /// No description provided for @resume.
  ///
  /// In zh, this message translates to:
  /// **'继续播放'**
  String get resume;

  /// No description provided for @enterServerAddress.
  ///
  /// In zh, this message translates to:
  /// **'请输入服务器地址'**
  String get enterServerAddress;

  /// No description provided for @serverAddressFormatError.
  ///
  /// In zh, this message translates to:
  /// **'服务器地址格式错误'**
  String get serverAddressFormatError;

  /// No description provided for @backupAndRestore.
  ///
  /// In zh, this message translates to:
  /// **'备份与还原'**
  String get backupAndRestore;

  /// No description provided for @backupSettings.
  ///
  /// In zh, this message translates to:
  /// **'同时备份本机设置'**
  String get backupSettings;

  /// No description provided for @backupSettingsDescription.
  ///
  /// In zh, this message translates to:
  /// **'除服务器外，同时把本机的应用设置写入备份'**
  String get backupSettingsDescription;

  /// No description provided for @backup.
  ///
  /// In zh, this message translates to:
  /// **'备份'**
  String get backup;

  /// No description provided for @backupToLocal.
  ///
  /// In zh, this message translates to:
  /// **'备份到本地'**
  String get backupToLocal;

  /// No description provided for @backupToLocalDescription.
  ///
  /// In zh, this message translates to:
  /// **'将所有服务器保存为 JSON 文件'**
  String get backupToLocalDescription;

  /// No description provided for @restoreFromLocal.
  ///
  /// In zh, this message translates to:
  /// **'从本地还原'**
  String get restoreFromLocal;

  /// No description provided for @restoreFromLocalDescription.
  ///
  /// In zh, this message translates to:
  /// **'选择本地配置文件进行还原'**
  String get restoreFromLocalDescription;

  /// No description provided for @webDavConfig.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 配置'**
  String get webDavConfig;

  /// No description provided for @webDavConfigDescription.
  ///
  /// In zh, this message translates to:
  /// **'设置 WebDAV 服务器地址、帐号和文件路径'**
  String get webDavConfigDescription;

  /// No description provided for @webDavFilePath.
  ///
  /// In zh, this message translates to:
  /// **'文件路径'**
  String get webDavFilePath;

  /// No description provided for @enterWebDavFilePath.
  ///
  /// In zh, this message translates to:
  /// **'请填写文件路径'**
  String get enterWebDavFilePath;

  /// No description provided for @backupToWebDav.
  ///
  /// In zh, this message translates to:
  /// **'备份到 WebDAV'**
  String get backupToWebDav;

  /// No description provided for @backupToWebDavDescription.
  ///
  /// In zh, this message translates to:
  /// **'保存配置文件到 WebDAV'**
  String get backupToWebDavDescription;

  /// No description provided for @backupToWebDavWarning.
  ///
  /// In zh, this message translates to:
  /// **'相同文件路径下的备份将被覆盖'**
  String get backupToWebDavWarning;

  /// No description provided for @restoreFromWebDav.
  ///
  /// In zh, this message translates to:
  /// **'从 WebDAV 还原'**
  String get restoreFromWebDav;

  /// No description provided for @restoreFromWebDavDescription.
  ///
  /// In zh, this message translates to:
  /// **'从 WebDAV 获取配置文件并进行还原'**
  String get restoreFromWebDavDescription;

  /// No description provided for @backupPrivacyNote.
  ///
  /// In zh, this message translates to:
  /// **'备份文件未加密，包含所有服务器访问令牌与凭据（WebDAV 密码、字幕与 Trakt 凭据），请勿外传。'**
  String get backupPrivacyNote;

  /// No description provided for @webDavHttpsRequired.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 地址必须使用 HTTPS'**
  String get webDavHttpsRequired;

  /// No description provided for @traktReauthRequired.
  ///
  /// In zh, this message translates to:
  /// **'Trakt 登录已过期，请重新登录'**
  String get traktReauthRequired;

  /// No description provided for @restoreWarning.
  ///
  /// In zh, this message translates to:
  /// **'还原将覆盖当前已存在的服务器'**
  String get restoreWarning;

  /// No description provided for @backupSuccess.
  ///
  /// In zh, this message translates to:
  /// **'备份成功'**
  String get backupSuccess;

  /// No description provided for @backupFailed.
  ///
  /// In zh, this message translates to:
  /// **'备份失败'**
  String get backupFailed;

  /// No description provided for @restoreSuccess.
  ///
  /// In zh, this message translates to:
  /// **'还原成功'**
  String get restoreSuccess;

  /// No description provided for @restoreFailed.
  ///
  /// In zh, this message translates to:
  /// **'还原失败'**
  String get restoreFailed;

  /// No description provided for @onlineSubtitles.
  ///
  /// In zh, this message translates to:
  /// **'在线字幕'**
  String get onlineSubtitles;

  /// No description provided for @onlineSubtitlesDescription.
  ///
  /// In zh, this message translates to:
  /// **'播放器可从 OpenSubtitles 和 ASSRT（射手网伪）搜索并下载字幕。两者都需要你自己的凭据：opensubtitles.com 的免费 API Key（Consumers 页面申请）以及 assrt.net 用户面板中的 Token。'**
  String get onlineSubtitlesDescription;

  /// No description provided for @openSubtitlesApiKey.
  ///
  /// In zh, this message translates to:
  /// **'OpenSubtitles API Key'**
  String get openSubtitlesApiKey;

  /// No description provided for @openSubtitlesApiKeyDescription.
  ///
  /// In zh, this message translates to:
  /// **'以 Api-Key 请求头发送；未登录账号每天可下载 5 条字幕'**
  String get openSubtitlesApiKeyDescription;

  /// No description provided for @assrtToken.
  ///
  /// In zh, this message translates to:
  /// **'ASSRT Token'**
  String get assrtToken;

  /// No description provided for @assrtTokenDescription.
  ///
  /// In zh, this message translates to:
  /// **'assrt.net 提供的 32 位 Token；配额为每分钟 20 次请求'**
  String get assrtTokenDescription;

  /// No description provided for @externalPlayers.
  ///
  /// In zh, this message translates to:
  /// **'外部播放器'**
  String get externalPlayers;

  /// No description provided for @enableExternalMpv.
  ///
  /// In zh, this message translates to:
  /// **'开启外部 mpv 播放器'**
  String get enableExternalMpv;

  /// No description provided for @enableExternalMpvDescription.
  ///
  /// In zh, this message translates to:
  /// **'开启后详情页中将会显示外部 mpv 播放器按钮'**
  String get enableExternalMpvDescription;

  /// No description provided for @externalMpvPath.
  ///
  /// In zh, this message translates to:
  /// **'外部 mpv 播放器位置'**
  String get externalMpvPath;

  /// No description provided for @externalMpvUseSystemProxy.
  ///
  /// In zh, this message translates to:
  /// **'外部 mpv 使用系统代理'**
  String get externalMpvUseSystemProxy;

  /// No description provided for @externalMpvUseSystemProxyDescription.
  ///
  /// In zh, this message translates to:
  /// **'启动外部 mpv 时将套用当前系统代理'**
  String get externalMpvUseSystemProxyDescription;

  /// No description provided for @externalPlayerPathDescription.
  ///
  /// In zh, this message translates to:
  /// **'未选择则使用环境变量位置'**
  String get externalPlayerPathDescription;

  /// No description provided for @externalPlayerPathHint.
  ///
  /// In zh, this message translates to:
  /// **'C:\\path\\to\\player.exe'**
  String get externalPlayerPathHint;

  /// No description provided for @selectExternalMpvPath.
  ///
  /// In zh, this message translates to:
  /// **'选择外部 mpv 播放器位置'**
  String get selectExternalMpvPath;

  /// No description provided for @browse.
  ///
  /// In zh, this message translates to:
  /// **'浏览'**
  String get browse;

  /// No description provided for @playWithExternalMpv.
  ///
  /// In zh, this message translates to:
  /// **'使用外部 mpv 播放'**
  String get playWithExternalMpv;

  /// No description provided for @externalPlayerNotFound.
  ///
  /// In zh, this message translates to:
  /// **'未找到外部播放器：{executable}，请在设置中指定其位置'**
  String externalPlayerNotFound(String executable);

  /// No description provided for @markProgress.
  ///
  /// In zh, this message translates to:
  /// **'标记为已观看进度'**
  String get markProgress;

  /// No description provided for @removeFromResume.
  ///
  /// In zh, this message translates to:
  /// **'从继续观看中移除'**
  String get removeFromResume;

  /// No description provided for @removedFromResume.
  ///
  /// In zh, this message translates to:
  /// **'已从继续观看中移除'**
  String get removedFromResume;

  /// No description provided for @moreActions.
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get moreActions;

  /// No description provided for @moreFrom.
  ///
  /// In zh, this message translates to:
  /// **'更多来自 {name}'**
  String moreFrom(String name);

  /// No description provided for @lastPlayedOn.
  ///
  /// In zh, this message translates to:
  /// **'上次观看 {date}'**
  String lastPlayedOn(String date);

  /// No description provided for @showLastPlayedDate.
  ///
  /// In zh, this message translates to:
  /// **'显示上次观看日期'**
  String get showLastPlayedDate;

  /// No description provided for @showLastPlayedDateDescription.
  ///
  /// In zh, this message translates to:
  /// **'在详情页显示该项目上次播放的日期'**
  String get showLastPlayedDateDescription;

  /// No description provided for @jumpToEpisode.
  ///
  /// In zh, this message translates to:
  /// **'跳转到指定集数'**
  String get jumpToEpisode;

  /// No description provided for @jumpToEpisodeHint.
  ///
  /// In zh, this message translates to:
  /// **'输入要跳至的集数'**
  String get jumpToEpisodeHint;

  /// No description provided for @jump.
  ///
  /// In zh, this message translates to:
  /// **'跳转'**
  String get jump;

  /// No description provided for @episodeNotFound.
  ///
  /// In zh, this message translates to:
  /// **'本季中没有第 {number} 集'**
  String episodeNotFound(int number);

  /// No description provided for @markPlayed.
  ///
  /// In zh, this message translates to:
  /// **'标记为已观看'**
  String get markPlayed;

  /// No description provided for @markUnplayed.
  ///
  /// In zh, this message translates to:
  /// **'标记为未观看'**
  String get markUnplayed;

  /// No description provided for @serverAddress.
  ///
  /// In zh, this message translates to:
  /// **'服务器地址'**
  String get serverAddress;

  /// No description provided for @displayName.
  ///
  /// In zh, this message translates to:
  /// **'显示名称'**
  String get displayName;

  /// No description provided for @username.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get username;

  /// No description provided for @password.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get password;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @login.
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get login;

  /// No description provided for @remove.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get remove;

  /// No description provided for @edit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get edit;

  /// No description provided for @reconnect.
  ///
  /// In zh, this message translates to:
  /// **'重新登录'**
  String get reconnect;

  /// No description provided for @general.
  ///
  /// In zh, this message translates to:
  /// **'通用'**
  String get general;

  /// No description provided for @mediaLibrary.
  ///
  /// In zh, this message translates to:
  /// **'媒体库'**
  String get mediaLibrary;

  /// No description provided for @player.
  ///
  /// In zh, this message translates to:
  /// **'播放器'**
  String get player;

  /// No description provided for @interaction.
  ///
  /// In zh, this message translates to:
  /// **'交互'**
  String get interaction;

  /// No description provided for @network.
  ///
  /// In zh, this message translates to:
  /// **'网络'**
  String get network;

  /// No description provided for @about.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get about;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  /// No description provided for @themeMode.
  ///
  /// In zh, this message translates to:
  /// **'主题模式'**
  String get themeMode;

  /// No description provided for @themeModeDescription.
  ///
  /// In zh, this message translates to:
  /// **'深色、浅色或跟随系统'**
  String get themeModeDescription;

  /// No description provided for @themeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get themeLight;

  /// No description provided for @theme.
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get theme;

  /// No description provided for @closeToTray.
  ///
  /// In zh, this message translates to:
  /// **'关闭时最小化到托盘'**
  String get closeToTray;

  /// No description provided for @checkUpdatesOnStartup.
  ///
  /// In zh, this message translates to:
  /// **'启动时检查更新'**
  String get checkUpdatesOnStartup;

  /// No description provided for @checkUpdatesOnStartupDescription.
  ///
  /// In zh, this message translates to:
  /// **'每次启动向 GitHub 查询一次最新发布版本'**
  String get checkUpdatesOnStartupDescription;

  /// No description provided for @checkForUpdates.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get checkForUpdates;

  /// No description provided for @checkingForUpdates.
  ///
  /// In zh, this message translates to:
  /// **'正在检查更新…'**
  String get checkingForUpdates;

  /// No description provided for @upToDate.
  ///
  /// In zh, this message translates to:
  /// **'已是最新版本'**
  String get upToDate;

  /// No description provided for @updateAvailable.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 {version}'**
  String updateAvailable(String version);

  /// No description provided for @viewRelease.
  ///
  /// In zh, this message translates to:
  /// **'查看发布页'**
  String get viewRelease;

  /// No description provided for @dataCache.
  ///
  /// In zh, this message translates to:
  /// **'数据缓存'**
  String get dataCache;

  /// No description provided for @imageCache.
  ///
  /// In zh, this message translates to:
  /// **'图片缓存'**
  String get imageCache;

  /// No description provided for @clearCache.
  ///
  /// In zh, this message translates to:
  /// **'清空缓存'**
  String get clearCache;

  /// No description provided for @ignoreCertificate.
  ///
  /// In zh, this message translates to:
  /// **'忽略 SSL 证书校验'**
  String get ignoreCertificate;

  /// No description provided for @proxy.
  ///
  /// In zh, this message translates to:
  /// **'HTTP 代理'**
  String get proxy;

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @loading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载…'**
  String get loading;

  /// No description provided for @addServerDescription.
  ///
  /// In zh, this message translates to:
  /// **'连接 Emby 服务器，凭据仅保存在本机安全存储中'**
  String get addServerDescription;

  /// No description provided for @reconnectDescription.
  ///
  /// In zh, this message translates to:
  /// **'此服务器需要重新验证；密码不会被保存'**
  String get reconnectDescription;

  /// No description provided for @displayNameHint.
  ///
  /// In zh, this message translates to:
  /// **'留空时使用服务器名称'**
  String get displayNameHint;

  /// No description provided for @requiredField.
  ///
  /// In zh, this message translates to:
  /// **'此项不能为空'**
  String get requiredField;

  /// No description provided for @note.
  ///
  /// In zh, this message translates to:
  /// **'备注'**
  String get note;

  /// No description provided for @noteHint.
  ///
  /// In zh, this message translates to:
  /// **'可选，仅保存在本机'**
  String get noteHint;

  /// No description provided for @serverRoutes.
  ///
  /// In zh, this message translates to:
  /// **'服务器线路'**
  String get serverRoutes;

  /// No description provided for @serverRoutesDescription.
  ///
  /// In zh, this message translates to:
  /// **'同一服务器的其它地址。启动时按顺序（主地址优先）选择首个可用线路；也可在此处或播放器内切换。'**
  String get serverRoutesDescription;

  /// No description provided for @addRoute.
  ///
  /// In zh, this message translates to:
  /// **'添加线路'**
  String get addRoute;

  /// No description provided for @routeName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get routeName;

  /// No description provided for @mainRoute.
  ///
  /// In zh, this message translates to:
  /// **'主地址'**
  String get mainRoute;

  /// No description provided for @changePassword.
  ///
  /// In zh, this message translates to:
  /// **'修改密码'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In zh, this message translates to:
  /// **'当前密码'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In zh, this message translates to:
  /// **'新密码'**
  String get newPassword;

  /// No description provided for @confirmPassword.
  ///
  /// In zh, this message translates to:
  /// **'确认新密码'**
  String get confirmPassword;

  /// No description provided for @passwordMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的新密码不一致'**
  String get passwordMismatch;

  /// No description provided for @passwordCurrentWrong.
  ///
  /// In zh, this message translates to:
  /// **'当前密码不正确'**
  String get passwordCurrentWrong;

  /// No description provided for @passwordChanged.
  ///
  /// In zh, this message translates to:
  /// **'密码已修改'**
  String get passwordChanged;

  /// No description provided for @privateServer.
  ///
  /// In zh, this message translates to:
  /// **'私密服务器'**
  String get privateServer;

  /// No description provided for @privateServerDescription.
  ///
  /// In zh, this message translates to:
  /// **'设为私密后，隐藏私密服务器时不会出现在服务器列表、聚合页和搜索中'**
  String get privateServerDescription;

  /// No description provided for @showPrivateServers.
  ///
  /// In zh, this message translates to:
  /// **'显示私密服务器'**
  String get showPrivateServers;

  /// No description provided for @hidePrivateServers.
  ///
  /// In zh, this message translates to:
  /// **'隐藏私密服务器'**
  String get hidePrivateServers;

  /// No description provided for @editServer.
  ///
  /// In zh, this message translates to:
  /// **'编辑服务器'**
  String get editServer;

  /// No description provided for @chooseIcon.
  ///
  /// In zh, this message translates to:
  /// **'选择图标'**
  String get chooseIcon;

  /// No description provided for @removeServerTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除服务器'**
  String get removeServerTitle;

  /// No description provided for @removeServerMessage.
  ///
  /// In zh, this message translates to:
  /// **'确定要删除“{name}”吗？本机保存的令牌和该服务器的缓存也会被清除。'**
  String removeServerMessage(String name);

  /// No description provided for @connected.
  ///
  /// In zh, this message translates to:
  /// **'已连接'**
  String get connected;

  /// No description provided for @connecting.
  ///
  /// In zh, this message translates to:
  /// **'正在连接'**
  String get connecting;

  /// No description provided for @reauthRequired.
  ///
  /// In zh, this message translates to:
  /// **'需要重新登录'**
  String get reauthRequired;

  /// No description provided for @manageServer.
  ///
  /// In zh, this message translates to:
  /// **'管理服务器'**
  String get manageServer;

  /// No description provided for @noServers.
  ///
  /// In zh, this message translates to:
  /// **'尚未添加服务器'**
  String get noServers;

  /// No description provided for @partialFailure.
  ///
  /// In zh, this message translates to:
  /// **'部分服务器暂时不可用，已保留其余结果'**
  String get partialFailure;

  /// No description provided for @staleCacheNotice.
  ///
  /// In zh, this message translates to:
  /// **'正在显示离线缓存；播放和修改操作已停用'**
  String get staleCacheNotice;

  /// No description provided for @enterSearch.
  ///
  /// In zh, this message translates to:
  /// **'输入关键字开始搜索'**
  String get enterSearch;

  /// No description provided for @noSearchResults.
  ///
  /// In zh, this message translates to:
  /// **'没有找到相关内容'**
  String get noSearchResults;

  /// No description provided for @serverFilter.
  ///
  /// In zh, this message translates to:
  /// **'服务器'**
  String get serverFilter;

  /// No description provided for @typeFilter.
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get typeFilter;

  /// No description provided for @sort.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get sort;

  /// No description provided for @newest.
  ///
  /// In zh, this message translates to:
  /// **'最新加入'**
  String get newest;

  /// No description provided for @nameSort.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get nameSort;

  /// No description provided for @back.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get back;

  /// No description provided for @scrollLeft.
  ///
  /// In zh, this message translates to:
  /// **'向左滚动'**
  String get scrollLeft;

  /// No description provided for @scrollRight.
  ///
  /// In zh, this message translates to:
  /// **'向右滚动'**
  String get scrollRight;

  /// No description provided for @minimize.
  ///
  /// In zh, this message translates to:
  /// **'最小化'**
  String get minimize;

  /// No description provided for @maximize.
  ///
  /// In zh, this message translates to:
  /// **'最大化'**
  String get maximize;

  /// No description provided for @restore.
  ///
  /// In zh, this message translates to:
  /// **'还原'**
  String get restore;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

  /// No description provided for @items.
  ///
  /// In zh, this message translates to:
  /// **'项'**
  String get items;

  /// No description provided for @loadingFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载失败'**
  String get loadingFailed;

  /// No description provided for @searchAcrossServers.
  ///
  /// In zh, this message translates to:
  /// **'并发搜索所有已登录服务器'**
  String get searchAcrossServers;

  /// No description provided for @settingsDescription.
  ///
  /// In zh, this message translates to:
  /// **'仅显示当前可用且会实际生效的选项'**
  String get settingsDescription;

  /// No description provided for @languageAndAppearance.
  ///
  /// In zh, this message translates to:
  /// **'语言与外观'**
  String get languageAndAppearance;

  /// No description provided for @languageDescription.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统或固定界面语言'**
  String get languageDescription;

  /// No description provided for @followSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get followSystem;

  /// No description provided for @accentColor.
  ///
  /// In zh, this message translates to:
  /// **'强调色'**
  String get accentColor;

  /// No description provided for @compactDensity.
  ///
  /// In zh, this message translates to:
  /// **'紧凑界面密度'**
  String get compactDensity;

  /// No description provided for @compactDensityDescription.
  ///
  /// In zh, this message translates to:
  /// **'减少控件和列表间距'**
  String get compactDensityDescription;

  /// No description provided for @behavior.
  ///
  /// In zh, this message translates to:
  /// **'应用行为'**
  String get behavior;

  /// No description provided for @closeToTrayDescription.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口后继续在系统托盘运行'**
  String get closeToTrayDescription;

  /// No description provided for @startupPage.
  ///
  /// In zh, this message translates to:
  /// **'启动页面'**
  String get startupPage;

  /// No description provided for @homeModules.
  ///
  /// In zh, this message translates to:
  /// **'首页模块'**
  String get homeModules;

  /// No description provided for @enabledLibraries.
  ///
  /// In zh, this message translates to:
  /// **'启用的媒体库'**
  String get enabledLibraries;

  /// No description provided for @enabledLibrariesDescription.
  ///
  /// In zh, this message translates to:
  /// **'按服务器控制首页和媒体库中显示的内容'**
  String get enabledLibrariesDescription;

  /// No description provided for @allLibrariesEnabled.
  ///
  /// In zh, this message translates to:
  /// **'全部媒体库已启用'**
  String get allLibrariesEnabled;

  /// No description provided for @enabledLibraryCount.
  ///
  /// In zh, this message translates to:
  /// **'已启用 {count} 个媒体库'**
  String enabledLibraryCount(int count);

  /// No description provided for @selectAtLeastOneLibrary.
  ///
  /// In zh, this message translates to:
  /// **'至少保留一个媒体库'**
  String get selectAtLeastOneLibrary;

  /// No description provided for @showHero.
  ///
  /// In zh, this message translates to:
  /// **'每日推荐'**
  String get showHero;

  /// No description provided for @showHeroDescription.
  ///
  /// In zh, this message translates to:
  /// **'首页顶部随机推荐未观看的影片，每天更新'**
  String get showHeroDescription;

  /// No description provided for @recommendFilter.
  ///
  /// In zh, this message translates to:
  /// **'每日推荐过滤'**
  String get recommendFilter;

  /// No description provided for @recommendFilterDescription.
  ///
  /// In zh, this message translates to:
  /// **'符合过滤等级或类型的影片将不再出现在每日推荐中，多个条目用换行分隔'**
  String get recommendFilterDescription;

  /// No description provided for @posterRatings.
  ///
  /// In zh, this message translates to:
  /// **'海报显示评分'**
  String get posterRatings;

  /// No description provided for @artworkAndCache.
  ///
  /// In zh, this message translates to:
  /// **'图片与缓存'**
  String get artworkAndCache;

  /// No description provided for @imageQuality.
  ///
  /// In zh, this message translates to:
  /// **'图片质量'**
  String get imageQuality;

  /// No description provided for @low.
  ///
  /// In zh, this message translates to:
  /// **'低'**
  String get low;

  /// No description provided for @medium.
  ///
  /// In zh, this message translates to:
  /// **'中'**
  String get medium;

  /// No description provided for @high.
  ///
  /// In zh, this message translates to:
  /// **'高'**
  String get high;

  /// No description provided for @original.
  ///
  /// In zh, this message translates to:
  /// **'原始'**
  String get original;

  /// No description provided for @offlineCacheDescription.
  ///
  /// In zh, this message translates to:
  /// **'服务器不可用时允许浏览已缓存数据'**
  String get offlineCacheDescription;

  /// No description provided for @cacheRetention.
  ///
  /// In zh, this message translates to:
  /// **'缓存有效期'**
  String get cacheRetention;

  /// No description provided for @days.
  ///
  /// In zh, this message translates to:
  /// **'天'**
  String get days;

  /// No description provided for @clearCacheDescription.
  ///
  /// In zh, this message translates to:
  /// **'清除 API 数据与封面图片缓存'**
  String get clearCacheDescription;

  /// No description provided for @cacheCleared.
  ///
  /// In zh, this message translates to:
  /// **'缓存已清空'**
  String get cacheCleared;

  /// No description provided for @playbackAndRendering.
  ///
  /// In zh, this message translates to:
  /// **'播放与渲染'**
  String get playbackAndRendering;

  /// No description provided for @hardwareDecode.
  ///
  /// In zh, this message translates to:
  /// **'硬件解码'**
  String get hardwareDecode;

  /// No description provided for @hardwareDecodeDescription.
  ///
  /// In zh, this message translates to:
  /// **'使用安全预设，失败时自动回退'**
  String get hardwareDecodeDescription;

  /// No description provided for @renderQuality.
  ///
  /// In zh, this message translates to:
  /// **'渲染质量'**
  String get renderQuality;

  /// No description provided for @balanced.
  ///
  /// In zh, this message translates to:
  /// **'均衡'**
  String get balanced;

  /// No description provided for @quality.
  ///
  /// In zh, this message translates to:
  /// **'高质量'**
  String get quality;

  /// No description provided for @compatibility.
  ///
  /// In zh, this message translates to:
  /// **'兼容'**
  String get compatibility;

  /// No description provided for @displayPriority.
  ///
  /// In zh, this message translates to:
  /// **'显示优先级'**
  String get displayPriority;

  /// No description provided for @displayPriorityDescription.
  ///
  /// In zh, this message translates to:
  /// **'决定 HDR 与杜比视界内容以何种方式呈现'**
  String get displayPriorityDescription;

  /// No description provided for @displayPriorityAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get displayPriorityAuto;

  /// No description provided for @displayPriorityDolbyVision.
  ///
  /// In zh, this message translates to:
  /// **'杜比视界优先'**
  String get displayPriorityDolbyVision;

  /// No description provided for @displayPriorityHdr.
  ///
  /// In zh, this message translates to:
  /// **'HDR 优先'**
  String get displayPriorityHdr;

  /// No description provided for @displayPrioritySdr.
  ///
  /// In zh, this message translates to:
  /// **'SDR 优先'**
  String get displayPrioritySdr;

  /// No description provided for @hdrPassthrough.
  ///
  /// In zh, this message translates to:
  /// **'HDR 直通'**
  String get hdrPassthrough;

  /// No description provided for @hdrPassthroughDescription.
  ///
  /// In zh, this message translates to:
  /// **'向系统标记 HDR 输出，需要 D3D11 直通后端'**
  String get hdrPassthroughDescription;

  /// No description provided for @hdrPassthroughAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get hdrPassthroughAuto;

  /// No description provided for @on.
  ///
  /// In zh, this message translates to:
  /// **'开启'**
  String get on;

  /// No description provided for @doviSoftwareDecode.
  ///
  /// In zh, this message translates to:
  /// **'杜比视界软解修正颜色'**
  String get doviSoftwareDecode;

  /// No description provided for @doviSoftwareDecodeDescription.
  ///
  /// In zh, this message translates to:
  /// **'无 HDR10 兼容层的纯杜比视界片源优先软解修正颜色；其余保持硬解，可在播放器内切换 HW/SW'**
  String get doviSoftwareDecodeDescription;

  /// No description provided for @startFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'默认全屏播放'**
  String get startFullscreen;

  /// No description provided for @hideShellDuringPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放时隐藏主界面'**
  String get hideShellDuringPlayback;

  /// No description provided for @languageAndTracks.
  ///
  /// In zh, this message translates to:
  /// **'语言与轨道'**
  String get languageAndTracks;

  /// No description provided for @preferredAudioLanguage.
  ///
  /// In zh, this message translates to:
  /// **'首选音频语言'**
  String get preferredAudioLanguage;

  /// No description provided for @primarySubtitleLanguage.
  ///
  /// In zh, this message translates to:
  /// **'主字幕语言'**
  String get primarySubtitleLanguage;

  /// No description provided for @secondarySubtitles.
  ///
  /// In zh, this message translates to:
  /// **'启用次字幕'**
  String get secondarySubtitles;

  /// No description provided for @secondarySubtitleLanguage.
  ///
  /// In zh, this message translates to:
  /// **'次字幕语言'**
  String get secondarySubtitleLanguage;

  /// No description provided for @languageCodeHint.
  ///
  /// In zh, this message translates to:
  /// **'使用 ISO 语言代码，如 zh、en、jpn'**
  String get languageCodeHint;

  /// No description provided for @versionPreference.
  ///
  /// In zh, this message translates to:
  /// **'媒体版本匹配规则'**
  String get versionPreference;

  /// No description provided for @versionPreferenceDescription.
  ///
  /// In zh, this message translates to:
  /// **'按优先级填写关键字，用逗号分隔'**
  String get versionPreferenceDescription;

  /// No description provided for @introSkipMode.
  ///
  /// In zh, this message translates to:
  /// **'跳过片头片尾'**
  String get introSkipMode;

  /// No description provided for @introSkipModeDescription.
  ///
  /// In zh, this message translates to:
  /// **'当服务器提供片头/片尾标记，或在播放器内为某部剧设置了范围时的行为'**
  String get introSkipModeDescription;

  /// No description provided for @introSkipOff.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get introSkipOff;

  /// No description provided for @introSkipShowButton.
  ///
  /// In zh, this message translates to:
  /// **'显示跳过按钮'**
  String get introSkipShowButton;

  /// No description provided for @introSkipAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动跳过（5 秒倒计时）'**
  String get introSkipAuto;

  /// No description provided for @autoSkipIntro.
  ///
  /// In zh, this message translates to:
  /// **'自动跳过片头'**
  String get autoSkipIntro;

  /// No description provided for @autoSkipIntroDescription.
  ///
  /// In zh, this message translates to:
  /// **'使用 Emby IntroStart / IntroEnd 标记'**
  String get autoSkipIntroDescription;

  /// No description provided for @audioSubtitleAndCache.
  ///
  /// In zh, this message translates to:
  /// **'音频、字幕与缓存'**
  String get audioSubtitleAndCache;

  /// No description provided for @cacheSize.
  ///
  /// In zh, this message translates to:
  /// **'播放器缓存大小'**
  String get cacheSize;

  /// No description provided for @cacheDuration.
  ///
  /// In zh, this message translates to:
  /// **'播放器缓存时长'**
  String get cacheDuration;

  /// No description provided for @forceStereo.
  ///
  /// In zh, this message translates to:
  /// **'强制立体声输出'**
  String get forceStereo;

  /// No description provided for @stretchImageSubtitles.
  ///
  /// In zh, this message translates to:
  /// **'缩放图形字幕'**
  String get stretchImageSubtitles;

  /// No description provided for @subtitleSize.
  ///
  /// In zh, this message translates to:
  /// **'字幕字号'**
  String get subtitleSize;

  /// No description provided for @subtitleBorder.
  ///
  /// In zh, this message translates to:
  /// **'字幕描边'**
  String get subtitleBorder;

  /// No description provided for @subtitleStyle.
  ///
  /// In zh, this message translates to:
  /// **'字幕样式'**
  String get subtitleStyle;

  /// No description provided for @subtitleStyleDescription.
  ///
  /// In zh, this message translates to:
  /// **'在播放器内修改的样式会自动同步到这里'**
  String get subtitleStyleDescription;

  /// No description provided for @subtitleFont.
  ///
  /// In zh, this message translates to:
  /// **'字幕字体'**
  String get subtitleFont;

  /// No description provided for @subtitleFontHint.
  ///
  /// In zh, this message translates to:
  /// **'留空使用 mpv 默认字体；填写系统或已导入字体的名称，如 Microsoft YaHei'**
  String get subtitleFontHint;

  /// No description provided for @importedFonts.
  ///
  /// In zh, this message translates to:
  /// **'已导入字体'**
  String get importedFonts;

  /// No description provided for @importedFontsDescription.
  ///
  /// In zh, this message translates to:
  /// **'添加 TTF / OTF 字体文件，播放器的字幕字体列表中也会出现'**
  String get importedFontsDescription;

  /// No description provided for @importedFontsCount.
  ///
  /// In zh, this message translates to:
  /// **'已导入 {count} 个字体文件'**
  String importedFontsCount(int count);

  /// No description provided for @importFont.
  ///
  /// In zh, this message translates to:
  /// **'导入字体'**
  String get importFont;

  /// No description provided for @subtitlePosition.
  ///
  /// In zh, this message translates to:
  /// **'字幕位置'**
  String get subtitlePosition;

  /// No description provided for @subtitleShadowOffset.
  ///
  /// In zh, this message translates to:
  /// **'字幕阴影'**
  String get subtitleShadowOffset;

  /// No description provided for @subtitleScale.
  ///
  /// In zh, this message translates to:
  /// **'字幕缩放'**
  String get subtitleScale;

  /// No description provided for @subtitleBold.
  ///
  /// In zh, this message translates to:
  /// **'字幕粗体'**
  String get subtitleBold;

  /// No description provided for @subtitleAssOverride.
  ///
  /// In zh, this message translates to:
  /// **'覆盖 ASS/SSA 样式'**
  String get subtitleAssOverride;

  /// No description provided for @subtitleAssOverrideDescription.
  ///
  /// In zh, this message translates to:
  /// **'是否用上述样式覆盖 ASS 字幕自带的排版'**
  String get subtitleAssOverrideDescription;

  /// No description provided for @assOverrideNo.
  ///
  /// In zh, this message translates to:
  /// **'否'**
  String get assOverrideNo;

  /// No description provided for @assOverrideYes.
  ///
  /// In zh, this message translates to:
  /// **'是'**
  String get assOverrideYes;

  /// No description provided for @assOverrideScale.
  ///
  /// In zh, this message translates to:
  /// **'仅缩放'**
  String get assOverrideScale;

  /// No description provided for @assOverrideForce.
  ///
  /// In zh, this message translates to:
  /// **'强制'**
  String get assOverrideForce;

  /// No description provided for @assOverrideStrip.
  ///
  /// In zh, this message translates to:
  /// **'去除样式'**
  String get assOverrideStrip;

  /// No description provided for @subtitleColor.
  ///
  /// In zh, this message translates to:
  /// **'字幕颜色'**
  String get subtitleColor;

  /// No description provided for @subtitleBorderColor.
  ///
  /// In zh, this message translates to:
  /// **'描边颜色'**
  String get subtitleBorderColor;

  /// No description provided for @subtitleShadowColor.
  ///
  /// In zh, this message translates to:
  /// **'阴影颜色'**
  String get subtitleShadowColor;

  /// No description provided for @colorHint.
  ///
  /// In zh, this message translates to:
  /// **'#AARRGGBB'**
  String get colorHint;

  /// No description provided for @secondarySubtitlePosition.
  ///
  /// In zh, this message translates to:
  /// **'次字幕位置'**
  String get secondarySubtitlePosition;

  /// No description provided for @secondarySubtitleAssOverride.
  ///
  /// In zh, this message translates to:
  /// **'次字幕覆盖 ASS/SSA 样式'**
  String get secondarySubtitleAssOverride;

  /// No description provided for @advanced.
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get advanced;

  /// No description provided for @customMpvConfig.
  ///
  /// In zh, this message translates to:
  /// **'自定义 mpv.conf'**
  String get customMpvConfig;

  /// No description provided for @customMpvConfigDescription.
  ///
  /// In zh, this message translates to:
  /// **'整份注入 mpv；主壳的结构化选项（硬解、渲染、字幕、缓存、代理）优先级更高'**
  String get customMpvConfigDescription;

  /// No description provided for @openInEditor.
  ///
  /// In zh, this message translates to:
  /// **'在编辑器中打开'**
  String get openInEditor;

  /// No description provided for @mpvConfigSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存 mpv.conf'**
  String get mpvConfigSaved;

  /// No description provided for @customMpvOptions.
  ///
  /// In zh, this message translates to:
  /// **'自定义 mpv 参数'**
  String get customMpvOptions;

  /// No description provided for @customMpvOptionsDescription.
  ///
  /// In zh, this message translates to:
  /// **'每行一个 key=value；渲染、认证、脚本与事件协议相关参数会被自动拦截'**
  String get customMpvOptionsDescription;

  /// No description provided for @acceptedOptions.
  ///
  /// In zh, this message translates to:
  /// **'将应用 {count} 个安全参数'**
  String acceptedOptions(int count);

  /// No description provided for @seekControls.
  ///
  /// In zh, this message translates to:
  /// **'跳转与长按操作'**
  String get seekControls;

  /// No description provided for @seekForward.
  ///
  /// In zh, this message translates to:
  /// **'快进步长'**
  String get seekForward;

  /// No description provided for @seekBackward.
  ///
  /// In zh, this message translates to:
  /// **'快退步长'**
  String get seekBackward;

  /// No description provided for @holdSpeed.
  ///
  /// In zh, this message translates to:
  /// **'长按倍速播放速率'**
  String get holdSpeed;

  /// No description provided for @holdSpeedDescription.
  ///
  /// In zh, this message translates to:
  /// **'长按 → 或鼠标右键时的倍速，松开后恢复'**
  String get holdSpeedDescription;

  /// No description provided for @httpProxy.
  ///
  /// In zh, this message translates to:
  /// **'HTTP 代理'**
  String get httpProxy;

  /// No description provided for @httpProxyDescription.
  ///
  /// In zh, this message translates to:
  /// **'留空表示直连；仅支持 HTTP 代理'**
  String get httpProxyDescription;

  /// No description provided for @security.
  ///
  /// In zh, this message translates to:
  /// **'安全'**
  String get security;

  /// No description provided for @ignoreCertificateWarning.
  ///
  /// In zh, this message translates to:
  /// **'会同时应用到 API 请求与后续启动的 mpv'**
  String get ignoreCertificateWarning;

  /// No description provided for @securityWarning.
  ///
  /// In zh, this message translates to:
  /// **'安全警告'**
  String get securityWarning;

  /// No description provided for @ignoreCertificateConfirm.
  ///
  /// In zh, this message translates to:
  /// **'忽略证书错误可能暴露账号令牌，仅应在你完全信任的网络中使用。确定继续吗？'**
  String get ignoreCertificateConfirm;

  /// No description provided for @continueAction.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get continueAction;

  /// No description provided for @invalidHttpProxy.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的 HTTP 代理地址'**
  String get invalidHttpProxy;

  /// No description provided for @logs.
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get logs;

  /// No description provided for @logDirectory.
  ///
  /// In zh, this message translates to:
  /// **'日志目录'**
  String get logDirectory;

  /// No description provided for @openFolder.
  ///
  /// In zh, this message translates to:
  /// **'打开文件夹'**
  String get openFolder;

  /// No description provided for @playerLogEnabled.
  ///
  /// In zh, this message translates to:
  /// **'播放器日志'**
  String get playerLogEnabled;

  /// No description provided for @playerLogEnabledDescription.
  ///
  /// In zh, this message translates to:
  /// **'开启后每次播放都会在日志目录写入一份 mpv 调试日志'**
  String get playerLogEnabledDescription;

  /// No description provided for @playerLogPrivacyNote.
  ///
  /// In zh, this message translates to:
  /// **'播放器日志包含隐私数据（媒体地址、访问令牌），分享前请注意。'**
  String get playerLogPrivacyNote;

  /// No description provided for @diagnosticLogNote.
  ///
  /// In zh, this message translates to:
  /// **'每次播放都会在日志目录写入一份精简诊断日志，记录加载与失败原因；访问令牌已自动隐去。'**
  String get diagnosticLogNote;

  /// No description provided for @playbackFailedHint.
  ///
  /// In zh, this message translates to:
  /// **'失败原因已写入诊断日志，可在「设置 → 日志」中查看。'**
  String get playbackFailedHint;

  /// No description provided for @aboutDescription.
  ///
  /// In zh, this message translates to:
  /// **'面向 Windows 的多服务器 Emby 客户端，使用 Flutter 桌面外壳与 Qt / libmpv 原生播放器。'**
  String get aboutDescription;

  /// No description provided for @details.
  ///
  /// In zh, this message translates to:
  /// **'详情'**
  String get details;

  /// No description provided for @noLibraries.
  ///
  /// In zh, this message translates to:
  /// **'没有可用的媒体库'**
  String get noLibraries;

  /// No description provided for @selectLibrary.
  ///
  /// In zh, this message translates to:
  /// **'选择媒体库'**
  String get selectLibrary;

  /// No description provided for @genres.
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get genres;

  /// No description provided for @tags.
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get tags;

  /// No description provided for @folders.
  ///
  /// In zh, this message translates to:
  /// **'文件夹'**
  String get folders;

  /// No description provided for @rating.
  ///
  /// In zh, this message translates to:
  /// **'评分'**
  String get rating;

  /// No description provided for @filter.
  ///
  /// In zh, this message translates to:
  /// **'筛选'**
  String get filter;

  /// No description provided for @playbackStatus.
  ///
  /// In zh, this message translates to:
  /// **'播放状态'**
  String get playbackStatus;

  /// No description provided for @any.
  ///
  /// In zh, this message translates to:
  /// **'任意'**
  String get any;

  /// No description provided for @notPlayed.
  ///
  /// In zh, this message translates to:
  /// **'未播放'**
  String get notPlayed;

  /// No description provided for @mediaType.
  ///
  /// In zh, this message translates to:
  /// **'媒体类型'**
  String get mediaType;

  /// No description provided for @year.
  ///
  /// In zh, this message translates to:
  /// **'年份'**
  String get year;

  /// No description provided for @studioFilter.
  ///
  /// In zh, this message translates to:
  /// **'工作室'**
  String get studioFilter;

  /// No description provided for @officialRating.
  ///
  /// In zh, this message translates to:
  /// **'官方评级'**
  String get officialRating;

  /// No description provided for @dateAdded.
  ///
  /// In zh, this message translates to:
  /// **'加入日期'**
  String get dateAdded;

  /// No description provided for @titleSort.
  ///
  /// In zh, this message translates to:
  /// **'标题'**
  String get titleSort;

  /// No description provided for @imdbRating.
  ///
  /// In zh, this message translates to:
  /// **'IMDb 评分'**
  String get imdbRating;

  /// No description provided for @criticRating.
  ///
  /// In zh, this message translates to:
  /// **'影评人评分'**
  String get criticRating;

  /// No description provided for @productionYear.
  ///
  /// In zh, this message translates to:
  /// **'出品年份'**
  String get productionYear;

  /// No description provided for @premiereDate.
  ///
  /// In zh, this message translates to:
  /// **'首映日期'**
  String get premiereDate;

  /// No description provided for @datePlayed.
  ///
  /// In zh, this message translates to:
  /// **'播放日期'**
  String get datePlayed;

  /// No description provided for @playbackDuration.
  ///
  /// In zh, this message translates to:
  /// **'播放时长'**
  String get playbackDuration;

  /// No description provided for @gridDensity.
  ///
  /// In zh, this message translates to:
  /// **'网格密度'**
  String get gridDensity;

  /// No description provided for @backToCategories.
  ///
  /// In zh, this message translates to:
  /// **'返回分类'**
  String get backToCategories;

  /// No description provided for @overview.
  ///
  /// In zh, this message translates to:
  /// **'剧情简介'**
  String get overview;

  /// No description provided for @cast.
  ///
  /// In zh, this message translates to:
  /// **'演职人员'**
  String get cast;

  /// No description provided for @favorite.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get favorite;

  /// No description provided for @unfavorite.
  ///
  /// In zh, this message translates to:
  /// **'取消收藏'**
  String get unfavorite;

  /// No description provided for @played.
  ///
  /// In zh, this message translates to:
  /// **'已观看'**
  String get played;

  /// No description provided for @unplayed.
  ///
  /// In zh, this message translates to:
  /// **'未观看'**
  String get unplayed;

  /// No description provided for @versions.
  ///
  /// In zh, this message translates to:
  /// **'媒体版本'**
  String get versions;

  /// No description provided for @audioTrack.
  ///
  /// In zh, this message translates to:
  /// **'音轨'**
  String get audioTrack;

  /// No description provided for @subtitleTrack.
  ///
  /// In zh, this message translates to:
  /// **'主字幕'**
  String get subtitleTrack;

  /// No description provided for @secondarySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'次字幕'**
  String get secondarySubtitle;

  /// No description provided for @chapters.
  ///
  /// In zh, this message translates to:
  /// **'章节'**
  String get chapters;

  /// No description provided for @similar.
  ///
  /// In zh, this message translates to:
  /// **'相似内容'**
  String get similar;

  /// No description provided for @studios.
  ///
  /// In zh, this message translates to:
  /// **'制作公司'**
  String get studios;

  /// No description provided for @externalLinks.
  ///
  /// In zh, this message translates to:
  /// **'外部链接'**
  String get externalLinks;

  /// No description provided for @mediaInfo.
  ///
  /// In zh, this message translates to:
  /// **'媒体信息'**
  String get mediaInfo;

  /// No description provided for @selectVersion.
  ///
  /// In zh, this message translates to:
  /// **'选择版本'**
  String get selectVersion;

  /// No description provided for @selectTrack.
  ///
  /// In zh, this message translates to:
  /// **'选择轨道'**
  String get selectTrack;

  /// No description provided for @noPlayback.
  ///
  /// In zh, this message translates to:
  /// **'暂无可播放版本'**
  String get noPlayback;

  /// No description provided for @offlineWrites.
  ///
  /// In zh, this message translates to:
  /// **'服务器离线时不能修改收藏或观看状态'**
  String get offlineWrites;

  /// No description provided for @chapterPlay.
  ///
  /// In zh, this message translates to:
  /// **'从此处播放'**
  String get chapterPlay;

  /// No description provided for @bitrate.
  ///
  /// In zh, this message translates to:
  /// **'码率'**
  String get bitrate;

  /// No description provided for @fileSize.
  ///
  /// In zh, this message translates to:
  /// **'文件大小'**
  String get fileSize;

  /// No description provided for @resolution.
  ///
  /// In zh, this message translates to:
  /// **'分辨率'**
  String get resolution;

  /// No description provided for @sourceName.
  ///
  /// In zh, this message translates to:
  /// **'版本名称'**
  String get sourceName;

  /// No description provided for @refreshDetails.
  ///
  /// In zh, this message translates to:
  /// **'刷新详情'**
  String get refreshDetails;

  /// No description provided for @off.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get off;

  /// No description provided for @seriesOverview.
  ///
  /// In zh, this message translates to:
  /// **'剧集概览'**
  String get seriesOverview;

  /// No description provided for @seasons.
  ///
  /// In zh, this message translates to:
  /// **'季'**
  String get seasons;

  /// No description provided for @seasonCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 季'**
  String seasonCount(int count);

  /// No description provided for @backToOverview.
  ///
  /// In zh, this message translates to:
  /// **'返回剧集概览'**
  String get backToOverview;

  /// No description provided for @continueSeries.
  ///
  /// In zh, this message translates to:
  /// **'继续观看'**
  String get continueSeries;

  /// No description provided for @noEpisodes.
  ///
  /// In zh, this message translates to:
  /// **'这一季还没有单集'**
  String get noEpisodes;

  /// No description provided for @episodeCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 集'**
  String episodeCount(int count);

  /// No description provided for @runtimeHoursMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时 {minutes} 分钟'**
  String runtimeHoursMinutes(int hours, int minutes);

  /// No description provided for @runtimeMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String runtimeMinutes(int minutes);

  /// No description provided for @runtimeSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{seconds} 秒'**
  String runtimeSeconds(int seconds);

  /// No description provided for @trakt.
  ///
  /// In zh, this message translates to:
  /// **'Trakt'**
  String get trakt;

  /// No description provided for @traktSync.
  ///
  /// In zh, this message translates to:
  /// **'Trakt 同步'**
  String get traktSync;

  /// No description provided for @traktSyncDescription.
  ///
  /// In zh, this message translates to:
  /// **'将标记为已观看状态同步至 Trakt'**
  String get traktSyncDescription;

  /// No description provided for @traktClientId.
  ///
  /// In zh, this message translates to:
  /// **'客户端 ID'**
  String get traktClientId;

  /// No description provided for @traktCredentialsDescription.
  ///
  /// In zh, this message translates to:
  /// **'在 trakt.tv/oauth/applications 创建的应用凭据'**
  String get traktCredentialsDescription;

  /// No description provided for @traktWatchedThreshold.
  ///
  /// In zh, this message translates to:
  /// **'已观看阈值'**
  String get traktWatchedThreshold;

  /// No description provided for @traktWatchedThresholdDescription.
  ///
  /// In zh, this message translates to:
  /// **'播放超过该百分比才视为已观看并同步'**
  String get traktWatchedThresholdDescription;

  /// No description provided for @traktSignedInAs.
  ///
  /// In zh, this message translates to:
  /// **'已登录：{username}'**
  String traktSignedInAs(String username);

  /// No description provided for @traktNotSignedIn.
  ///
  /// In zh, this message translates to:
  /// **'未登录'**
  String get traktNotSignedIn;

  /// No description provided for @traktSignIn.
  ///
  /// In zh, this message translates to:
  /// **'点击登录 Trakt 账号'**
  String get traktSignIn;

  /// No description provided for @traktSignOut.
  ///
  /// In zh, this message translates to:
  /// **'登出 Trakt'**
  String get traktSignOut;

  /// No description provided for @traktSignOutConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定要注销 Trakt 吗'**
  String get traktSignOutConfirm;

  /// No description provided for @traktLoginTitle.
  ///
  /// In zh, this message translates to:
  /// **'登录 Trakt'**
  String get traktLoginTitle;

  /// No description provided for @traktLoginInstructions.
  ///
  /// In zh, this message translates to:
  /// **'请在浏览器打开 {url} 并输入代码 {code}'**
  String traktLoginInstructions(String url, String code);

  /// No description provided for @traktOpenBrowser.
  ///
  /// In zh, this message translates to:
  /// **'打开 Trakt 授权页'**
  String get traktOpenBrowser;

  /// No description provided for @traktWaitingForApproval.
  ///
  /// In zh, this message translates to:
  /// **'等待授权…'**
  String get traktWaitingForApproval;

  /// No description provided for @traktLoginFailed.
  ///
  /// In zh, this message translates to:
  /// **'Trakt 登录失败'**
  String get traktLoginFailed;

  /// No description provided for @traktLoginExpired.
  ///
  /// In zh, this message translates to:
  /// **'授权码已过期，请重新登录'**
  String get traktLoginExpired;

  /// No description provided for @traktLoginDenied.
  ///
  /// In zh, this message translates to:
  /// **'已取消授权'**
  String get traktLoginDenied;

  /// No description provided for @traktSignedIn.
  ///
  /// In zh, this message translates to:
  /// **'已登录 Trakt'**
  String get traktSignedIn;

  /// No description provided for @traktSignedOut.
  ///
  /// In zh, this message translates to:
  /// **'已登出 Trakt'**
  String get traktSignedOut;

  /// No description provided for @traktNeedsCredentials.
  ///
  /// In zh, this message translates to:
  /// **'请先填写客户端 ID'**
  String get traktNeedsCredentials;

  /// No description provided for @traktSyncNotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'Trakt 同步未开启'**
  String get traktSyncNotEnabled;

  /// No description provided for @directLinkPlayback.
  ///
  /// In zh, this message translates to:
  /// **'直链播放'**
  String get directLinkPlayback;

  /// No description provided for @diskCache.
  ///
  /// In zh, this message translates to:
  /// **'已缓存的视频将存入磁盘'**
  String get diskCache;

  /// No description provided for @diskCacheDescription.
  ///
  /// In zh, this message translates to:
  /// **'开启后播放器把缓冲数据写入磁盘目录，占用磁盘空间换取更少重新缓冲'**
  String get diskCacheDescription;

  /// No description provided for @maxDiskCacheSize.
  ///
  /// In zh, this message translates to:
  /// **'最大磁盘缓存大小'**
  String get maxDiskCacheSize;

  /// No description provided for @clearDiskCache.
  ///
  /// In zh, this message translates to:
  /// **'清空磁盘缓存'**
  String get clearDiskCache;

  /// No description provided for @diskCacheCleared.
  ///
  /// In zh, this message translates to:
  /// **'磁盘缓存已清空'**
  String get diskCacheCleared;

  /// No description provided for @clearDiskCacheDescription.
  ///
  /// In zh, this message translates to:
  /// **'删除磁盘缓存目录里的缓存文件'**
  String get clearDiskCacheDescription;

  /// No description provided for @strmDirectLinkPlay.
  ///
  /// In zh, this message translates to:
  /// **'strm 直链播放'**
  String get strmDirectLinkPlay;

  /// No description provided for @strmDirectLinkPlayDescription.
  ///
  /// In zh, this message translates to:
  /// **'开启后当 strm 文件可获取直链地址时进行直链播放；部分服务器不兼容，仅在需要时开启'**
  String get strmDirectLinkPlayDescription;

  /// No description provided for @tvChannelDirectLinkPlay.
  ///
  /// In zh, this message translates to:
  /// **'电视直播直链播放'**
  String get tvChannelDirectLinkPlay;

  /// No description provided for @tvChannelDirectLinkPlayDescription.
  ///
  /// In zh, this message translates to:
  /// **'开启后当播放电视直播时通过直链播放'**
  String get tvChannelDirectLinkPlayDescription;

  /// No description provided for @useHttp2.
  ///
  /// In zh, this message translates to:
  /// **'使用 HTTP/2 协议'**
  String get useHttp2;

  /// No description provided for @useHttp2Description.
  ///
  /// In zh, this message translates to:
  /// **'开启后播放器用 HTTP/2 与服务器通信（媒体流本身仍由 mpv 以 HTTP/1.1 拉取）'**
  String get useHttp2Description;

  /// No description provided for @liveTv.
  ///
  /// In zh, this message translates to:
  /// **'电视直播'**
  String get liveTv;

  /// No description provided for @liveTvChannel.
  ///
  /// In zh, this message translates to:
  /// **'直播频道'**
  String get liveTvChannel;

  /// No description provided for @sortServers.
  ///
  /// In zh, this message translates to:
  /// **'排序服务器'**
  String get sortServers;

  /// No description provided for @sortServersHint.
  ///
  /// In zh, this message translates to:
  /// **'拖动左侧手柄调整顺序，改动会立即保存'**
  String get sortServersHint;

  /// No description provided for @chapterNumber.
  ///
  /// In zh, this message translates to:
  /// **'章节 {number}'**
  String chapterNumber(int number);

  /// No description provided for @viewAll.
  ///
  /// In zh, this message translates to:
  /// **'查看全部'**
  String get viewAll;

  /// No description provided for @viewMore.
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get viewMore;

  /// No description provided for @errorTitle.
  ///
  /// In zh, this message translates to:
  /// **'出了点问题'**
  String get errorTitle;

  /// No description provided for @errorGeneric.
  ///
  /// In zh, this message translates to:
  /// **'没能载入内容，请重试'**
  String get errorGeneric;

  /// No description provided for @errorDetails.
  ///
  /// In zh, this message translates to:
  /// **'技术详情'**
  String get errorDetails;

  /// No description provided for @emptyAddServer.
  ///
  /// In zh, this message translates to:
  /// **'添加服务器'**
  String get emptyAddServer;

  /// No description provided for @emptyClearFilters.
  ///
  /// In zh, this message translates to:
  /// **'清除筛选'**
  String get emptyClearFilters;

  /// No description provided for @nowPlaying.
  ///
  /// In zh, this message translates to:
  /// **'正在播放'**
  String get nowPlaying;

  /// No description provided for @selectedItem.
  ///
  /// In zh, this message translates to:
  /// **'已选'**
  String get selectedItem;

  /// No description provided for @settingsSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索设置…'**
  String get settingsSearchHint;

  /// No description provided for @settingsGroupPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放与渲染'**
  String get settingsGroupPlayback;

  /// No description provided for @settingsGroupSubtitles.
  ///
  /// In zh, this message translates to:
  /// **'字幕与弹幕'**
  String get settingsGroupSubtitles;

  /// No description provided for @settingsGroupAdvanced.
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get settingsGroupAdvanced;

  /// No description provided for @settingsGroupGeneral.
  ///
  /// In zh, this message translates to:
  /// **'常规'**
  String get settingsGroupGeneral;

  /// No description provided for @showAllSettings.
  ///
  /// In zh, this message translates to:
  /// **'显示全部'**
  String get showAllSettings;

  /// No description provided for @collapseSection.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get collapseSection;

  /// No description provided for @expandSection.
  ///
  /// In zh, this message translates to:
  /// **'展开'**
  String get expandSection;

  /// No description provided for @shortcutSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get shortcutSearch;

  /// No description provided for @shortcutRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get shortcutRefresh;

  /// No description provided for @shortcutPlayPause.
  ///
  /// In zh, this message translates to:
  /// **'播放或暂停'**
  String get shortcutPlayPause;

  /// No description provided for @shortcutToggleSidebar.
  ///
  /// In zh, this message translates to:
  /// **'切换侧栏'**
  String get shortcutToggleSidebar;

  /// No description provided for @shortcutsTitle.
  ///
  /// In zh, this message translates to:
  /// **'快捷键'**
  String get shortcutsTitle;

  /// No description provided for @loginFailed.
  ///
  /// In zh, this message translates to:
  /// **'登录失败'**
  String get loginFailed;

  /// No description provided for @connectToServer.
  ///
  /// In zh, this message translates to:
  /// **'连接到你的 Emby 服务器'**
  String get connectToServer;

  /// No description provided for @enterValidServerAddress.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的服务器地址'**
  String get enterValidServerAddress;

  /// No description provided for @enterUsername.
  ///
  /// In zh, this message translates to:
  /// **'请输入用户名'**
  String get enterUsername;

  /// No description provided for @recentlyUsed.
  ///
  /// In zh, this message translates to:
  /// **'最近使用'**
  String get recentlyUsed;

  /// No description provided for @connectAction.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get connectAction;

  /// No description provided for @confirmClearTitle.
  ///
  /// In zh, this message translates to:
  /// **'清除本剧设置？'**
  String get confirmClearTitle;

  /// No description provided for @confirmClearBody.
  ///
  /// In zh, this message translates to:
  /// **'这项操作无法撤销。'**
  String get confirmClearBody;

  /// No description provided for @confirmAction.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get confirmAction;

  /// No description provided for @undo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get undo;

  /// No description provided for @aboutFontCredit.
  ///
  /// In zh, this message translates to:
  /// **'界面字体使用 MiSans 可变字体，版权 © 小米科技有限责任公司所有；本软件未改编字体文件。'**
  String get aboutFontCredit;

  /// No description provided for @aboutFontLicenseLink.
  ///
  /// In zh, this message translates to:
  /// **'查看 MiSans 字体知识产权许可协议（官网）'**
  String get aboutFontLicenseLink;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
