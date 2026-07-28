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
  /// **'首页 Hero'**
  String get showHero;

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

  /// No description provided for @advanced.
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get advanced;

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
  /// **'长按右键倍速'**
  String get holdSpeed;

  /// No description provided for @holdSpeedDescription.
  ///
  /// In zh, this message translates to:
  /// **'松开后恢复正常速度'**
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

  /// No description provided for @chapterNumber.
  ///
  /// In zh, this message translates to:
  /// **'章节 {number}'**
  String chapterNumber(int number);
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
