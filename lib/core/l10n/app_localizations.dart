import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @libraryAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get libraryAll;

  /// No description provided for @libraryGenres.
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get libraryGenres;

  /// No description provided for @libraryTags.
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get libraryTags;

  /// No description provided for @libraryFolders.
  ///
  /// In zh, this message translates to:
  /// **'文件夹'**
  String get libraryFolders;

  /// No description provided for @libraryFilters.
  ///
  /// In zh, this message translates to:
  /// **'筛选'**
  String get libraryFilters;

  /// No description provided for @libraryItemCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项'**
  String libraryItemCount(int count);

  /// No description provided for @serverListPrefs.
  ///
  /// In zh, this message translates to:
  /// **'列表显示偏好'**
  String get serverListPrefs;

  /// No description provided for @serverMore.
  ///
  /// In zh, this message translates to:
  /// **'更多操作'**
  String get serverMore;

  /// No description provided for @serverEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑服务器'**
  String get serverEdit;

  /// No description provided for @serverRemoveLocal.
  ///
  /// In zh, this message translates to:
  /// **'从本机移除'**
  String get serverRemoveLocal;

  /// No description provided for @listNameAsc.
  ///
  /// In zh, this message translates to:
  /// **'名称升序'**
  String get listNameAsc;

  /// No description provided for @listNameDesc.
  ///
  /// In zh, this message translates to:
  /// **'名称降序'**
  String get listNameDesc;

  /// No description provided for @listCompact.
  ///
  /// In zh, this message translates to:
  /// **'紧凑列表'**
  String get listCompact;

  /// No description provided for @listStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准列表'**
  String get listStandard;

  /// No description provided for @serverAlias.
  ///
  /// In zh, this message translates to:
  /// **'本机显示名称'**
  String get serverAlias;

  /// No description provided for @serverPort.
  ///
  /// In zh, this message translates to:
  /// **'端口'**
  String get serverPort;

  /// No description provided for @serverPath.
  ///
  /// In zh, this message translates to:
  /// **'路径'**
  String get serverPath;

  /// No description provided for @serverLoginHint.
  ///
  /// In zh, this message translates to:
  /// **'修改地址或账号需要重新登录，不回填原密码。'**
  String get serverLoginHint;

  /// No description provided for @serverUrlInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的 HTTP 或 HTTPS 地址、端口和路径。'**
  String get serverUrlInvalid;

  /// No description provided for @serverEditConflict.
  ///
  /// In zh, this message translates to:
  /// **'账号已变更或已存在。请重新打开该记录，或使用“添加服务器”。'**
  String get serverEditConflict;

  /// No description provided for @maximizeWindow.
  ///
  /// In zh, this message translates to:
  /// **'最大化'**
  String get maximizeWindow;

  /// No description provided for @refreshPage.
  ///
  /// In zh, this message translates to:
  /// **'刷新当前页'**
  String get refreshPage;

  /// No description provided for @searchAllServers.
  ///
  /// In zh, this message translates to:
  /// **'搜索全部服务器'**
  String get searchAllServers;

  /// No description provided for @cachedLibraries.
  ///
  /// In zh, this message translates to:
  /// **'正在显示已缓存的媒体库'**
  String get cachedLibraries;

  /// No description provided for @cachedHomeItems.
  ///
  /// In zh, this message translates to:
  /// **'正在显示已缓存的媒体'**
  String get cachedHomeItems;

  /// No description provided for @accountUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'此账号已移除或隐藏。'**
  String get accountUnavailable;

  /// No description provided for @switchSearchToAll.
  ///
  /// In zh, this message translates to:
  /// **'当前仅搜索此服务器。点击搜索全部服务器。'**
  String get switchSearchToAll;

  /// No description provided for @switchSearchToCurrent.
  ///
  /// In zh, this message translates to:
  /// **'当前搜索全部服务器。点击仅搜索此服务器。'**
  String get switchSearchToCurrent;

  /// No description provided for @searchCurrent.
  ///
  /// In zh, this message translates to:
  /// **'搜索当前服务器'**
  String get searchCurrent;

  /// No description provided for @netSources.
  ///
  /// In zh, this message translates to:
  /// **'订阅管理'**
  String get netSources;

  /// No description provided for @netSourceLabel.
  ///
  /// In zh, this message translates to:
  /// **'订阅名称'**
  String get netSourceLabel;

  /// No description provided for @netAdd.
  ///
  /// In zh, this message translates to:
  /// **'添加订阅'**
  String get netAdd;

  /// No description provided for @netEditSource.
  ///
  /// In zh, this message translates to:
  /// **'编辑订阅'**
  String get netEditSource;

  /// No description provided for @netDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除订阅'**
  String get netDelete;

  /// No description provided for @netDeleteHint.
  ///
  /// In zh, this message translates to:
  /// **'删除当前订阅前，请先切换连接。'**
  String get netDeleteHint;

  /// No description provided for @netSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get netSave;

  /// No description provided for @netRefresh.
  ///
  /// In zh, this message translates to:
  /// **'立即更新'**
  String get netRefresh;

  /// No description provided for @netVia.
  ///
  /// In zh, this message translates to:
  /// **'更新线路'**
  String get netVia;

  /// No description provided for @netCurrent.
  ///
  /// In zh, this message translates to:
  /// **'当前连接'**
  String get netCurrent;

  /// No description provided for @netInterval.
  ///
  /// In zh, this message translates to:
  /// **'自动更新间隔'**
  String get netInterval;

  /// No description provided for @netEnabled.
  ///
  /// In zh, this message translates to:
  /// **'参与自动更新'**
  String get netEnabled;

  /// No description provided for @netNever.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get netNever;

  /// No description provided for @netHours.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时'**
  String netHours(int hours);

  /// No description provided for @netGroup.
  ///
  /// In zh, this message translates to:
  /// **'节点分组'**
  String get netGroup;

  /// No description provided for @netAll.
  ///
  /// In zh, this message translates to:
  /// **'所有节点'**
  String get netAll;

  /// No description provided for @netFilter.
  ///
  /// In zh, this message translates to:
  /// **'按节点名称筛选'**
  String get netFilter;

  /// No description provided for @netLatency.
  ///
  /// In zh, this message translates to:
  /// **'测试延迟'**
  String get netLatency;

  /// No description provided for @netUse.
  ///
  /// In zh, this message translates to:
  /// **'使用所选节点'**
  String get netUse;

  /// No description provided for @netEmpty.
  ///
  /// In zh, this message translates to:
  /// **'尚未添加订阅。'**
  String get netEmpty;

  /// No description provided for @netNoMatches.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的节点。'**
  String get netNoMatches;

  /// No description provided for @netSummary.
  ///
  /// In zh, this message translates to:
  /// **'可用节点 {count} 个，格式不支持或超出数量限制 {skipped} 个'**
  String netSummary(int count, int skipped);

  /// No description provided for @netSubHttp.
  ///
  /// In zh, this message translates to:
  /// **'没能下载订阅，请向服务商确认链接是否有效。'**
  String get netSubHttp;

  /// No description provided for @netSubTimeout.
  ///
  /// In zh, this message translates to:
  /// **'订阅下载超时。请重试或切换下载线路。'**
  String get netSubTimeout;

  /// No description provided for @netSubTls.
  ///
  /// In zh, this message translates to:
  /// **'无法安全连接订阅网站，请检查系统时间或联系服务商。'**
  String get netSubTls;

  /// No description provided for @netSubDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载线路无法完成订阅请求。请检查网络或切换线路。'**
  String get netSubDownload;

  /// No description provided for @netSubRoute.
  ///
  /// In zh, this message translates to:
  /// **'网络连接失败，请重新连接后再试。'**
  String get netSubRoute;

  /// No description provided for @netSubRedirect.
  ///
  /// In zh, this message translates to:
  /// **'订阅链接跳转后无法安全下载，请向服务商索取直接下载链接。'**
  String get netSubRedirect;

  /// No description provided for @netSubSize.
  ///
  /// In zh, this message translates to:
  /// **'订阅超过 2 MiB 上限。请使用较小的订阅。'**
  String get netSubSize;

  /// No description provided for @netSubEncoding.
  ///
  /// In zh, this message translates to:
  /// **'无法打开订阅文件，请重新下载或向服务商索取未压缩的文件。'**
  String get netSubEncoding;

  /// No description provided for @netSubDocument.
  ///
  /// In zh, this message translates to:
  /// **'无法读取订阅，请使用包含节点的 Clash 订阅或节点链接列表。'**
  String get netSubDocument;

  /// No description provided for @netSubNodes.
  ///
  /// In zh, this message translates to:
  /// **'这个订阅里没有可用的节点，请向服务商确认订阅格式。'**
  String get netSubNodes;

  /// No description provided for @netSubDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'这个订阅地址已存在。要重新下载，请选择已有订阅并更新。'**
  String get netSubDuplicate;

  /// No description provided for @netSubFull.
  ///
  /// In zh, this message translates to:
  /// **'最多可保存 32 个订阅。请先移除不再使用的订阅。'**
  String get netSubFull;

  /// No description provided for @netSubProbe.
  ///
  /// In zh, this message translates to:
  /// **'无法通过这个节点联网，请重试或换一个节点。'**
  String get netSubProbe;

  /// No description provided for @netSubSave.
  ///
  /// In zh, this message translates to:
  /// **'无法在本机保存网络配置。请检查磁盘空间和当前用户的写入权限。'**
  String get netSubSave;

  /// No description provided for @netSubAddress.
  ///
  /// In zh, this message translates to:
  /// **'订阅地址无效。请使用完整的 HTTPS 订阅链接。'**
  String get netSubAddress;

  /// No description provided for @netFailedKeep.
  ///
  /// In zh, this message translates to:
  /// **'更改未生效，已保留原连接和订阅列表。'**
  String get netFailedKeep;

  /// No description provided for @netDeferred.
  ///
  /// In zh, this message translates to:
  /// **'当前节点有变动，将在播放结束后重新验证并更新。'**
  String get netDeferred;

  /// No description provided for @netReplaced.
  ///
  /// In zh, this message translates to:
  /// **'原节点已移除，已改用原分组内验证可用的节点。'**
  String get netReplaced;

  /// No description provided for @netMissingGroup.
  ///
  /// In zh, this message translates to:
  /// **'原节点已移除，原分组没有可用替代。仍在使用原列表。'**
  String get netMissingGroup;

  /// No description provided for @netRoute.
  ///
  /// In zh, this message translates to:
  /// **'出口模式'**
  String get netRoute;

  /// No description provided for @netSetupTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置网络连接'**
  String get netSetupTitle;

  /// No description provided for @setupWelcome.
  ///
  /// In zh, this message translates to:
  /// **'欢迎使用 Seal Player'**
  String get setupWelcome;

  /// No description provided for @netSetupIntro.
  ///
  /// In zh, this message translates to:
  /// **'选择 Seal Player 的联网方式。确认之前不会登录或加载媒体库。'**
  String get netSetupIntro;

  /// No description provided for @netMigrate.
  ///
  /// In zh, this message translates to:
  /// **'请确认旧版代理设置。保存的服务器与登录状态不会改变。'**
  String get netMigrate;

  /// No description provided for @netDirect.
  ///
  /// In zh, this message translates to:
  /// **'直连'**
  String get netDirect;

  /// No description provided for @netSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统代理'**
  String get netSystem;

  /// No description provided for @netSubscription.
  ///
  /// In zh, this message translates to:
  /// **'通过内置代理'**
  String get netSubscription;

  /// No description provided for @netInherit.
  ///
  /// In zh, this message translates to:
  /// **'跟随主开关'**
  String get netInherit;

  /// No description provided for @netEmbyDefault.
  ///
  /// In zh, this message translates to:
  /// **'跟随 Emby 默认出口'**
  String get netEmbyDefault;

  /// No description provided for @netServerExit.
  ///
  /// In zh, this message translates to:
  /// **'此服务器的网络出口'**
  String get netServerExit;

  /// No description provided for @netDefaultExit.
  ///
  /// In zh, this message translates to:
  /// **'默认网络出口'**
  String get netDefaultExit;

  /// No description provided for @netSystemOff.
  ///
  /// In zh, this message translates to:
  /// **'系统代理已关闭，当前直连'**
  String get netSystemOff;

  /// No description provided for @netNeedNode.
  ///
  /// In zh, this message translates to:
  /// **'请先在订阅管理中启用订阅并选择节点。'**
  String get netNeedNode;

  /// No description provided for @netInactive.
  ///
  /// In zh, this message translates to:
  /// **'订阅已保存，尚未启用。'**
  String get netInactive;

  /// No description provided for @netActivate.
  ///
  /// In zh, this message translates to:
  /// **'使用此订阅'**
  String get netActivate;

  /// No description provided for @netPlaying.
  ///
  /// In zh, this message translates to:
  /// **'这项更改会中断播放，请停止播放后再试。'**
  String get netPlaying;

  /// No description provided for @netManual.
  ///
  /// In zh, this message translates to:
  /// **'使用手动上游代理'**
  String get netManual;

  /// No description provided for @netUrl.
  ///
  /// In zh, this message translates to:
  /// **'HTTPS 订阅地址'**
  String get netUrl;

  /// No description provided for @netBootstrap.
  ///
  /// In zh, this message translates to:
  /// **'首次下载订阅使用'**
  String get netBootstrap;

  /// No description provided for @netFetch.
  ///
  /// In zh, this message translates to:
  /// **'获取节点'**
  String get netFetch;

  /// No description provided for @netChoose.
  ///
  /// In zh, this message translates to:
  /// **'选择节点'**
  String get netChoose;

  /// No description provided for @netConnect.
  ///
  /// In zh, this message translates to:
  /// **'确认并连接'**
  String get netConnect;

  /// No description provided for @netStarting.
  ///
  /// In zh, this message translates to:
  /// **'正在连接网络…'**
  String get netStarting;

  /// No description provided for @netError.
  ///
  /// In zh, this message translates to:
  /// **'网络连接失败，暂时无法打开媒体库。请重试或更改连接方式。'**
  String get netError;

  /// No description provided for @netSystemError.
  ///
  /// In zh, this message translates to:
  /// **'无法使用当前系统代理，请检查 Windows 代理设置或换一种连接方式。'**
  String get netSystemError;

  /// No description provided for @netFetchError.
  ///
  /// In zh, this message translates to:
  /// **'没找到可用节点，请核对订阅链接或换一条下载线路。'**
  String get netFetchError;

  /// No description provided for @netEdit.
  ///
  /// In zh, this message translates to:
  /// **'更改连接方式'**
  String get netEdit;

  /// No description provided for @netActive.
  ///
  /// In zh, this message translates to:
  /// **'网络已就绪'**
  String get netActive;

  /// No description provided for @netInvalid.
  ///
  /// In zh, this message translates to:
  /// **'未找到可用的网络配置，请重新选择连接方式。'**
  String get netInvalid;

  /// No description provided for @netScope.
  ///
  /// In zh, this message translates to:
  /// **'仅读取 Windows 代理设置，不改变其他应用的联网方式。'**
  String get netScope;

  /// No description provided for @appTitle.
  ///
  /// In zh, this message translates to:
  /// **'Seal Player'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get navHome;

  /// No description provided for @navLibrary.
  ///
  /// In zh, this message translates to:
  /// **'媒体库'**
  String get navLibrary;

  /// No description provided for @navFavorites.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get navFavorites;

  /// No description provided for @navSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get navSearch;

  /// No description provided for @navServers.
  ///
  /// In zh, this message translates to:
  /// **'服务器'**
  String get navServers;

  /// No description provided for @navSettings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get navSettings;

  /// No description provided for @navDebugPlayer.
  ///
  /// In zh, this message translates to:
  /// **'播放器调试'**
  String get navDebugPlayer;

  /// No description provided for @navCollapsePane.
  ///
  /// In zh, this message translates to:
  /// **'收起导航'**
  String get navCollapsePane;

  /// No description provided for @navExpandPane.
  ///
  /// In zh, this message translates to:
  /// **'展开导航'**
  String get navExpandPane;

  /// No description provided for @navOpenPane.
  ///
  /// In zh, this message translates to:
  /// **'导航菜单'**
  String get navOpenPane;

  /// No description provided for @settingsLanguage.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get settingsLanguageSystem;

  /// No description provided for @seeAll.
  ///
  /// In zh, this message translates to:
  /// **'查看全部'**
  String get seeAll;

  /// No description provided for @back.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get back;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @switchRoute.
  ///
  /// In zh, this message translates to:
  /// **'切换线路'**
  String get switchRoute;

  /// No description provided for @errorUnauthorized.
  ///
  /// In zh, this message translates to:
  /// **'请重新登录此账号以继续访问媒体库。'**
  String get errorUnauthorized;

  /// No description provided for @errorForbidden.
  ///
  /// In zh, this message translates to:
  /// **'服务器拒绝访问，请检查账号权限。'**
  String get errorForbidden;

  /// No description provided for @signInAgain.
  ///
  /// In zh, this message translates to:
  /// **'重新登录'**
  String get signInAgain;

  /// No description provided for @signInAccountChanged.
  ///
  /// In zh, this message translates to:
  /// **'服务器或账号与原记录不符，已保留原登录信息。'**
  String get signInAccountChanged;

  /// No description provided for @errorUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上服务器。请检查网络，或切换到另一条线路。'**
  String get errorUnreachable;

  /// No description provided for @errorCertificate.
  ///
  /// In zh, this message translates to:
  /// **'服务器的证书不受信任。如果你信任这台服务器，可以在服务器列表里单独修改它的证书设置。'**
  String get errorCertificate;

  /// No description provided for @errorServer.
  ///
  /// In zh, this message translates to:
  /// **'服务器返回了错误（{code}）。请稍后重试。'**
  String errorServer(int code);

  /// No description provided for @emptyList.
  ///
  /// In zh, this message translates to:
  /// **'这里还没有内容'**
  String get emptyList;

  /// No description provided for @sortName.
  ///
  /// In zh, this message translates to:
  /// **'标题'**
  String get sortName;

  /// No description provided for @sortDateAdded.
  ///
  /// In zh, this message translates to:
  /// **'加入日期'**
  String get sortDateAdded;

  /// No description provided for @sortReleaseDate.
  ///
  /// In zh, this message translates to:
  /// **'首映日期'**
  String get sortReleaseDate;

  /// No description provided for @sortRating.
  ///
  /// In zh, this message translates to:
  /// **'社区评分'**
  String get sortRating;

  /// No description provided for @sortUpdated.
  ///
  /// In zh, this message translates to:
  /// **'更新日期'**
  String get sortUpdated;

  /// No description provided for @sortCritics.
  ///
  /// In zh, this message translates to:
  /// **'影评人评分'**
  String get sortCritics;

  /// No description provided for @sortYear.
  ///
  /// In zh, this message translates to:
  /// **'出品年份'**
  String get sortYear;

  /// No description provided for @sortOfficial.
  ///
  /// In zh, this message translates to:
  /// **'官方评级'**
  String get sortOfficial;

  /// No description provided for @sortPlayed.
  ///
  /// In zh, this message translates to:
  /// **'播放日期'**
  String get sortPlayed;

  /// No description provided for @sortRuntime.
  ///
  /// In zh, this message translates to:
  /// **'播放时长'**
  String get sortRuntime;

  /// No description provided for @sortRandom.
  ///
  /// In zh, this message translates to:
  /// **'随机'**
  String get sortRandom;

  /// No description provided for @sortMenu.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get sortMenu;

  /// No description provided for @sortReverseHint.
  ///
  /// In zh, this message translates to:
  /// **'再次选择当前排序项可反转顺序。'**
  String get sortReverseHint;

  /// No description provided for @sortAscending.
  ///
  /// In zh, this message translates to:
  /// **'升序，点击改为降序'**
  String get sortAscending;

  /// No description provided for @sortDescending.
  ///
  /// In zh, this message translates to:
  /// **'降序，点击改为升序'**
  String get sortDescending;

  /// No description provided for @filterAllPlayStates.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get filterAllPlayStates;

  /// No description provided for @filterUnplayed.
  ///
  /// In zh, this message translates to:
  /// **'未看'**
  String get filterUnplayed;

  /// No description provided for @filterPlayed.
  ///
  /// In zh, this message translates to:
  /// **'已看'**
  String get filterPlayed;

  /// No description provided for @filterAllGenres.
  ///
  /// In zh, this message translates to:
  /// **'全部类型'**
  String get filterAllGenres;

  /// No description provided for @filterAllYears.
  ///
  /// In zh, this message translates to:
  /// **'全部年份'**
  String get filterAllYears;

  /// No description provided for @continueWatching.
  ///
  /// In zh, this message translates to:
  /// **'继续观看'**
  String get continueWatching;

  /// No description provided for @latestIn.
  ///
  /// In zh, this message translates to:
  /// **'最新 · {library}'**
  String latestIn(String library);

  /// No description provided for @resume.
  ///
  /// In zh, this message translates to:
  /// **'继续播放'**
  String get resume;

  /// No description provided for @rowScrollBack.
  ///
  /// In zh, this message translates to:
  /// **'向左翻页'**
  String get rowScrollBack;

  /// No description provided for @rowScrollForward.
  ///
  /// In zh, this message translates to:
  /// **'向右翻页'**
  String get rowScrollForward;

  /// No description provided for @play.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get play;

  /// No description provided for @details.
  ///
  /// In zh, this message translates to:
  /// **'详情'**
  String get details;

  /// No description provided for @viewDetails.
  ///
  /// In zh, this message translates to:
  /// **'查看详情'**
  String get viewDetails;

  /// No description provided for @episodeDetails.
  ///
  /// In zh, this message translates to:
  /// **'当集详情'**
  String get episodeDetails;

  /// No description provided for @backToSeriesHome.
  ///
  /// In zh, this message translates to:
  /// **'返回剧集首页'**
  String get backToSeriesHome;

  /// No description provided for @overviewExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开'**
  String get overviewExpand;

  /// No description provided for @overviewCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get overviewCollapse;

  /// No description provided for @kindMovies.
  ///
  /// In zh, this message translates to:
  /// **'电影'**
  String get kindMovies;

  /// No description provided for @kindSeries.
  ///
  /// In zh, this message translates to:
  /// **'剧集'**
  String get kindSeries;

  /// No description provided for @kindEpisodes.
  ///
  /// In zh, this message translates to:
  /// **'单集'**
  String get kindEpisodes;

  /// No description provided for @kindCollections.
  ///
  /// In zh, this message translates to:
  /// **'合集'**
  String get kindCollections;

  /// No description provided for @kindPeople.
  ///
  /// In zh, this message translates to:
  /// **'演职员'**
  String get kindPeople;

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索电影、剧集、演员'**
  String get searchHint;

  /// No description provided for @searchPrompt.
  ///
  /// In zh, this message translates to:
  /// **'输入片名或人名开始搜索'**
  String get searchPrompt;

  /// No description provided for @searchEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有找到“{term}”'**
  String searchEmpty(String term);

  /// No description provided for @favoritesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有收藏。在详情页点心形按钮即可收藏。'**
  String get favoritesEmpty;

  /// No description provided for @loginTitle.
  ///
  /// In zh, this message translates to:
  /// **'添加 Emby 服务器'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'连接你的媒体库'**
  String get loginSubtitle;

  /// No description provided for @loginServerUrl.
  ///
  /// In zh, this message translates to:
  /// **'服务器地址'**
  String get loginServerUrl;

  /// No description provided for @loginUsername.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get loginUsername;

  /// No description provided for @loginPassword.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get loginPassword;

  /// No description provided for @loginAction.
  ///
  /// In zh, this message translates to:
  /// **'登录'**
  String get loginAction;

  /// No description provided for @loginFailed.
  ///
  /// In zh, this message translates to:
  /// **'登录失败'**
  String get loginFailed;

  /// No description provided for @loginWrongCredentials.
  ///
  /// In zh, this message translates to:
  /// **'用户名或密码不对。'**
  String get loginWrongCredentials;

  /// No description provided for @loginCertificate.
  ///
  /// In zh, this message translates to:
  /// **'服务器的证书不受信任。如果这是你自己的服务器（比如用了自签名证书），可以忽略证书错误后登录。'**
  String get loginCertificate;

  /// No description provided for @loginIgnoreCertificate.
  ///
  /// In zh, this message translates to:
  /// **'忽略并登录'**
  String get loginIgnoreCertificate;

  /// No description provided for @serverAdd.
  ///
  /// In zh, this message translates to:
  /// **'添加服务器'**
  String get serverAdd;

  /// No description provided for @serverRemove.
  ///
  /// In zh, this message translates to:
  /// **'移除'**
  String get serverRemove;

  /// No description provided for @serverRemoveTitle.
  ///
  /// In zh, this message translates to:
  /// **'移除“{name}”？'**
  String serverRemoveTitle(String name);

  /// No description provided for @serverRemoveBody.
  ///
  /// In zh, this message translates to:
  /// **'会删除此账号在本机的登录信息、线路和观看历史。服务器上的观看记录不受影响。'**
  String get serverRemoveBody;

  /// No description provided for @serverCurrent.
  ///
  /// In zh, this message translates to:
  /// **'当前使用'**
  String get serverCurrent;

  /// No description provided for @serverUse.
  ///
  /// In zh, this message translates to:
  /// **'切换到此服务器'**
  String get serverUse;

  /// No description provided for @serverRoutes.
  ///
  /// In zh, this message translates to:
  /// **'线路'**
  String get serverRoutes;

  /// No description provided for @routeManage.
  ///
  /// In zh, this message translates to:
  /// **'管理线路'**
  String get routeManage;

  /// No description provided for @routeAccount.
  ///
  /// In zh, this message translates to:
  /// **'{name} · {username}（自动复用当前账号）'**
  String routeAccount(String name, String username);

  /// No description provided for @routeReuse.
  ///
  /// In zh, this message translates to:
  /// **'已自动复用当前账号，无需重填密码。'**
  String get routeReuse;

  /// No description provided for @routeEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑线路'**
  String get routeEdit;

  /// No description provided for @routeSave.
  ///
  /// In zh, this message translates to:
  /// **'保存线路'**
  String get routeSave;

  /// No description provided for @routeCurrent.
  ///
  /// In zh, this message translates to:
  /// **'当前'**
  String get routeCurrent;

  /// No description provided for @routeProbe.
  ///
  /// In zh, this message translates to:
  /// **'测速'**
  String get routeProbe;

  /// No description provided for @routeUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'不可达'**
  String get routeUnreachable;

  /// No description provided for @routeIgnoreCert.
  ///
  /// In zh, this message translates to:
  /// **'忽略证书'**
  String get routeIgnoreCert;

  /// No description provided for @routeConflict.
  ///
  /// In zh, this message translates to:
  /// **'线路已存在、账号或服务器不匹配，或线路列表已变更。请核对地址和账号后重试。'**
  String get routeConflict;

  /// No description provided for @routeConfirmRemove.
  ///
  /// In zh, this message translates to:
  /// **'确定删除这条线路？'**
  String get routeConfirmRemove;

  /// No description provided for @routeAdd.
  ///
  /// In zh, this message translates to:
  /// **'添加线路'**
  String get routeAdd;

  /// No description provided for @routeRemove.
  ///
  /// In zh, this message translates to:
  /// **'删除线路'**
  String get routeRemove;

  /// No description provided for @routeName.
  ///
  /// In zh, this message translates to:
  /// **'线路名称（可选）'**
  String get routeName;

  /// No description provided for @routeNameHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：内网、反代'**
  String get routeNameHint;

  /// No description provided for @routeCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'这条线路用不了'**
  String get routeCheckFailed;

  /// No description provided for @sectionMediaInfo.
  ///
  /// In zh, this message translates to:
  /// **'媒体信息'**
  String get sectionMediaInfo;

  /// No description provided for @sectionCast.
  ///
  /// In zh, this message translates to:
  /// **'演职员'**
  String get sectionCast;

  /// No description provided for @sectionSimilar.
  ///
  /// In zh, this message translates to:
  /// **'相似影片'**
  String get sectionSimilar;

  /// No description provided for @favoriteAdd.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get favoriteAdd;

  /// No description provided for @favoriteRemove.
  ///
  /// In zh, this message translates to:
  /// **'取消收藏'**
  String get favoriteRemove;

  /// No description provided for @markPlayed.
  ///
  /// In zh, this message translates to:
  /// **'标记为已看'**
  String get markPlayed;

  /// No description provided for @markUnplayed.
  ///
  /// In zh, this message translates to:
  /// **'标记为未看'**
  String get markUnplayed;

  /// No description provided for @mediaFile.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get mediaFile;

  /// No description provided for @mediaVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get mediaVideo;

  /// No description provided for @mediaAudio.
  ///
  /// In zh, this message translates to:
  /// **'音频'**
  String get mediaAudio;

  /// No description provided for @mediaSubtitles.
  ///
  /// In zh, this message translates to:
  /// **'字幕'**
  String get mediaSubtitles;

  /// No description provided for @durationHm.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小时 {minutes} 分钟'**
  String durationHm(int hours, int minutes);

  /// No description provided for @durationM.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String durationM(int minutes);

  /// No description provided for @playFromStart.
  ///
  /// In zh, this message translates to:
  /// **'从头播放'**
  String get playFromStart;

  /// No description provided for @playerPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get playerPause;

  /// No description provided for @playerPinWindow.
  ///
  /// In zh, this message translates to:
  /// **'置顶播放窗口'**
  String get playerPinWindow;

  /// No description provided for @playerUnpinWindow.
  ///
  /// In zh, this message translates to:
  /// **'取消窗口置顶'**
  String get playerUnpinWindow;

  /// No description provided for @playerPreviousEpisode.
  ///
  /// In zh, this message translates to:
  /// **'上一集'**
  String get playerPreviousEpisode;

  /// No description provided for @playerNextEpisode.
  ///
  /// In zh, this message translates to:
  /// **'下一集'**
  String get playerNextEpisode;

  /// No description provided for @playerMute.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get playerMute;

  /// No description provided for @playerUnmute.
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get playerUnmute;

  /// No description provided for @playerVolume.
  ///
  /// In zh, this message translates to:
  /// **'音量 {value}'**
  String playerVolume(int value);

  /// No description provided for @playerVolumeBoost.
  ///
  /// In zh, this message translates to:
  /// **'增强'**
  String get playerVolumeBoost;

  /// No description provided for @playerMore.
  ///
  /// In zh, this message translates to:
  /// **'更多播放工具'**
  String get playerMore;

  /// No description provided for @playerSettings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get playerSettings;

  /// No description provided for @playerStats.
  ///
  /// In zh, this message translates to:
  /// **'统计信息'**
  String get playerStats;

  /// No description provided for @playerEpisodes.
  ///
  /// In zh, this message translates to:
  /// **'选集'**
  String get playerEpisodes;

  /// No description provided for @playerEpisodesFull.
  ///
  /// In zh, this message translates to:
  /// **'完整信息'**
  String get playerEpisodesFull;

  /// No description provided for @playerEpisodesNumber.
  ///
  /// In zh, this message translates to:
  /// **'仅集数'**
  String get playerEpisodesNumber;

  /// No description provided for @playerPrimarySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'主字幕'**
  String get playerPrimarySubtitle;

  /// No description provided for @playerSubtitleOff.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get playerSubtitleOff;

  /// No description provided for @playerSecondSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'次字幕'**
  String get playerSecondSubtitle;

  /// No description provided for @playerChapters.
  ///
  /// In zh, this message translates to:
  /// **'章节'**
  String get playerChapters;

  /// No description provided for @playerVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get playerVersion;

  /// No description provided for @playerSpeed.
  ///
  /// In zh, this message translates to:
  /// **'倍速'**
  String get playerSpeed;

  /// No description provided for @playerSoftwareDecoding.
  ///
  /// In zh, this message translates to:
  /// **'软件解码'**
  String get playerSoftwareDecoding;

  /// No description provided for @playerNow.
  ///
  /// In zh, this message translates to:
  /// **'当前 {decoder}'**
  String playerNow(String decoder);

  /// No description provided for @playerScreenshot.
  ///
  /// In zh, this message translates to:
  /// **'截图'**
  String get playerScreenshot;

  /// No description provided for @playerScreenshotSaved.
  ///
  /// In zh, this message translates to:
  /// **'截图已保存到 {path}'**
  String playerScreenshotSaved(String path);

  /// No description provided for @playerScreenshotFailed.
  ///
  /// In zh, this message translates to:
  /// **'截图失败。请在设置里检查截图保存目录。'**
  String get playerScreenshotFailed;

  /// No description provided for @playerFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'全屏'**
  String get playerFullscreen;

  /// No description provided for @playerExitFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'退出全屏'**
  String get playerExitFullscreen;

  /// No description provided for @playerReconnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在重新连接（{attempt}/{total}）'**
  String playerReconnecting(int attempt, int total);

  /// No description provided for @playerSlow.
  ///
  /// In zh, this message translates to:
  /// **'加载有点慢，可以在下方播放栏切换线路。'**
  String get playerSlow;

  /// No description provided for @playerNextIn.
  ///
  /// In zh, this message translates to:
  /// **'{seconds} 秒后播放下一集'**
  String playerNextIn(int seconds);

  /// No description provided for @playerPlayNow.
  ///
  /// In zh, this message translates to:
  /// **'立即播放'**
  String get playerPlayNow;

  /// No description provided for @settingsScreenshots.
  ///
  /// In zh, this message translates to:
  /// **'截图'**
  String get settingsScreenshots;

  /// No description provided for @settingsScreenshotDir.
  ///
  /// In zh, this message translates to:
  /// **'保存目录'**
  String get settingsScreenshotDir;

  /// No description provided for @settingsScreenshotFormat.
  ///
  /// In zh, this message translates to:
  /// **'格式'**
  String get settingsScreenshotFormat;

  /// No description provided for @settingsScreenshotSubtitles.
  ///
  /// In zh, this message translates to:
  /// **'截图包含字幕'**
  String get settingsScreenshotSubtitles;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

  /// No description provided for @playerSkipIntro.
  ///
  /// In zh, this message translates to:
  /// **'跳过片头'**
  String get playerSkipIntro;

  /// No description provided for @playerSkipCredits.
  ///
  /// In zh, this message translates to:
  /// **'跳过片尾'**
  String get playerSkipCredits;

  /// No description provided for @playerRoute.
  ///
  /// In zh, this message translates to:
  /// **'线路'**
  String get playerRoute;

  /// No description provided for @onlineSubTitle.
  ///
  /// In zh, this message translates to:
  /// **'在线搜索字幕'**
  String get onlineSubTitle;

  /// No description provided for @onlineSubNeedsKey.
  ///
  /// In zh, this message translates to:
  /// **'请先在“设置 > 字幕”中填写这个来源的密钥。'**
  String get onlineSubNeedsKey;

  /// No description provided for @onlineSubFailed.
  ///
  /// In zh, this message translates to:
  /// **'请求失败。请检查网络和密钥后重试。'**
  String get onlineSubFailed;

  /// No description provided for @onlineSubNone.
  ///
  /// In zh, this message translates to:
  /// **'没有找到字幕。换个关键词试试。'**
  String get onlineSubNone;

  /// No description provided for @onlineSubEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这个结果里没有可用的字幕文件。'**
  String get onlineSubEmpty;

  /// No description provided for @onlineSubArchive.
  ///
  /// In zh, this message translates to:
  /// **'不支持 {format} 压缩包。请选择其他结果。'**
  String onlineSubArchive(String format);

  /// No description provided for @onlineSubPickFile.
  ///
  /// In zh, this message translates to:
  /// **'选择要加载的字幕文件'**
  String get onlineSubPickFile;

  /// No description provided for @onlineSubDownloads.
  ///
  /// In zh, this message translates to:
  /// **'下载 {count} 次'**
  String onlineSubDownloads(int count);

  /// No description provided for @subStyleTitle.
  ///
  /// In zh, this message translates to:
  /// **'字幕样式'**
  String get subStyleTitle;

  /// No description provided for @subStyleAssNote.
  ///
  /// In zh, this message translates to:
  /// **'ASS 和 SSA 字幕自带样式。可在“设置 > 字幕”中选择要覆盖的样式。'**
  String get subStyleAssNote;

  /// No description provided for @subStyleDelay.
  ///
  /// In zh, this message translates to:
  /// **'字幕延迟'**
  String get subStyleDelay;

  /// No description provided for @subStyleFontSize.
  ///
  /// In zh, this message translates to:
  /// **'字号'**
  String get subStyleFontSize;

  /// No description provided for @subStyleScale.
  ///
  /// In zh, this message translates to:
  /// **'缩放'**
  String get subStyleScale;

  /// No description provided for @subStylePosition.
  ///
  /// In zh, this message translates to:
  /// **'位置'**
  String get subStylePosition;

  /// No description provided for @subStyleSecondPosition.
  ///
  /// In zh, this message translates to:
  /// **'次字幕位置'**
  String get subStyleSecondPosition;

  /// No description provided for @subStyleFont.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get subStyleFont;

  /// No description provided for @subStyleFontHint.
  ///
  /// In zh, this message translates to:
  /// **'字体名称，留空用默认字体'**
  String get subStyleFontHint;

  /// No description provided for @subStyleBold.
  ///
  /// In zh, this message translates to:
  /// **'粗体'**
  String get subStyleBold;

  /// No description provided for @subStyleColor.
  ///
  /// In zh, this message translates to:
  /// **'文字颜色'**
  String get subStyleColor;

  /// No description provided for @subStyleBorder.
  ///
  /// In zh, this message translates to:
  /// **'描边粗细'**
  String get subStyleBorder;

  /// No description provided for @subStyleBorderColor.
  ///
  /// In zh, this message translates to:
  /// **'描边颜色'**
  String get subStyleBorderColor;

  /// No description provided for @subStyleShadow.
  ///
  /// In zh, this message translates to:
  /// **'阴影'**
  String get subStyleShadow;

  /// No description provided for @subStyleShadowColor.
  ///
  /// In zh, this message translates to:
  /// **'阴影颜色'**
  String get subStyleShadowColor;

  /// No description provided for @danmaku.
  ///
  /// In zh, this message translates to:
  /// **'弹幕'**
  String get danmaku;

  /// No description provided for @danmakuShow.
  ///
  /// In zh, this message translates to:
  /// **'显示弹幕'**
  String get danmakuShow;

  /// No description provided for @danmakuOff.
  ///
  /// In zh, this message translates to:
  /// **'弹幕已关闭。'**
  String get danmakuOff;

  /// No description provided for @danmakuNeedsCredentials.
  ///
  /// In zh, this message translates to:
  /// **'请先在“设置 > 弹幕”填写弹弹play 的 AppId 和 AppSecret。'**
  String get danmakuNeedsCredentials;

  /// No description provided for @danmakuLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载弹幕…'**
  String get danmakuLoading;

  /// No description provided for @danmakuLoaded.
  ///
  /// In zh, this message translates to:
  /// **'{title} · {count} 条弹幕'**
  String danmakuLoaded(String title, int count);

  /// No description provided for @danmakuNotFound.
  ///
  /// In zh, this message translates to:
  /// **'没有找到匹配的番剧或集数。'**
  String get danmakuNotFound;

  /// No description provided for @danmakuFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载弹幕失败。请检查网络和密钥。'**
  String get danmakuFailed;

  /// No description provided for @danmakuChangeMatch.
  ///
  /// In zh, this message translates to:
  /// **'更换匹配的番剧'**
  String get danmakuChangeMatch;

  /// No description provided for @danmakuOpacity.
  ///
  /// In zh, this message translates to:
  /// **'不透明度'**
  String get danmakuOpacity;

  /// No description provided for @danmakuSize.
  ///
  /// In zh, this message translates to:
  /// **'字号'**
  String get danmakuSize;

  /// No description provided for @danmakuSpeed.
  ///
  /// In zh, this message translates to:
  /// **'滚动速度'**
  String get danmakuSpeed;

  /// No description provided for @danmakuArea.
  ///
  /// In zh, this message translates to:
  /// **'显示区域'**
  String get danmakuArea;

  /// No description provided for @danmakuMax.
  ///
  /// In zh, this message translates to:
  /// **'同屏数量上限'**
  String get danmakuMax;

  /// No description provided for @danmakuOffset.
  ///
  /// In zh, this message translates to:
  /// **'时间偏移'**
  String get danmakuOffset;

  /// No description provided for @danmakuOutline.
  ///
  /// In zh, this message translates to:
  /// **'描边'**
  String get danmakuOutline;

  /// No description provided for @danmakuBlock.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽'**
  String get danmakuBlock;

  /// No description provided for @danmakuBlockScroll.
  ///
  /// In zh, this message translates to:
  /// **'滚动弹幕'**
  String get danmakuBlockScroll;

  /// No description provided for @danmakuBlockTop.
  ///
  /// In zh, this message translates to:
  /// **'顶部弹幕'**
  String get danmakuBlockTop;

  /// No description provided for @danmakuBlockBottom.
  ///
  /// In zh, this message translates to:
  /// **'底部弹幕'**
  String get danmakuBlockBottom;

  /// No description provided for @danmakuBlockColored.
  ///
  /// In zh, this message translates to:
  /// **'彩色弹幕'**
  String get danmakuBlockColored;

  /// No description provided for @danmakuKeywords.
  ///
  /// In zh, this message translates to:
  /// **'屏蔽关键词'**
  String get danmakuKeywords;

  /// No description provided for @danmakuKeywordsHint.
  ///
  /// In zh, this message translates to:
  /// **'用逗号或换行分隔，正则表达式写成 /内容/'**
  String get danmakuKeywordsHint;

  /// No description provided for @settingsPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放配置'**
  String get settingsPlayback;

  /// No description provided for @settingsAudioDevice.
  ///
  /// In zh, this message translates to:
  /// **'音频输出设备'**
  String get settingsAudioDevice;

  /// No description provided for @settingsAudioDeviceAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get settingsAudioDeviceAuto;

  /// No description provided for @settingsPassthrough.
  ///
  /// In zh, this message translates to:
  /// **'音频直通'**
  String get settingsPassthrough;

  /// No description provided for @settingsPassthroughHint.
  ///
  /// In zh, this message translates to:
  /// **'把 AC3、E-AC3、DTS、DTS-HD、TrueHD 原样送给功放解码。没有功放或回音壁时不要开启。'**
  String get settingsPassthroughHint;

  /// No description provided for @settingsExclusive.
  ///
  /// In zh, this message translates to:
  /// **'独占模式'**
  String get settingsExclusive;

  /// No description provided for @settingsExclusiveHint.
  ///
  /// In zh, this message translates to:
  /// **'播放时独占音频设备，其他程序没有声音。'**
  String get settingsExclusiveHint;

  /// No description provided for @settingsFonts.
  ///
  /// In zh, this message translates to:
  /// **'字幕字体'**
  String get settingsFonts;

  /// No description provided for @settingsFontsHint.
  ///
  /// In zh, this message translates to:
  /// **'把 .ttf、.otf、.ttc 字体文件放进这个文件夹，下次播放时生效。现有 {count} 个文件。'**
  String settingsFontsHint(int count);

  /// No description provided for @settingsOpenFolder.
  ///
  /// In zh, this message translates to:
  /// **'打开文件夹'**
  String get settingsOpenFolder;

  /// No description provided for @settingsMpvConf.
  ///
  /// In zh, this message translates to:
  /// **'自定义播放选项（mpv.conf）'**
  String get settingsMpvConf;

  /// No description provided for @settingsMpvConfHint.
  ///
  /// In zh, this message translates to:
  /// **'每行填写一项，格式为“名称=值”。自定义选项会优先于上方设置，下次播放时生效。'**
  String get settingsMpvConfHint;

  /// No description provided for @settingsMpvConfIgnored.
  ///
  /// In zh, this message translates to:
  /// **'以下选项不受支持或由播放器管理，已忽略：{names}'**
  String settingsMpvConfIgnored(String names);

  /// No description provided for @settingsOnlineSub.
  ///
  /// In zh, this message translates to:
  /// **'在线字幕源'**
  String get settingsOnlineSub;

  /// No description provided for @settingsOpenSubtitlesKey.
  ///
  /// In zh, this message translates to:
  /// **'OpenSubtitles API Key'**
  String get settingsOpenSubtitlesKey;

  /// No description provided for @settingsAssrtToken.
  ///
  /// In zh, this message translates to:
  /// **'ASSRT Token'**
  String get settingsAssrtToken;

  /// No description provided for @settingsDandanAppId.
  ///
  /// In zh, this message translates to:
  /// **'弹弹play AppId'**
  String get settingsDandanAppId;

  /// No description provided for @settingsDandanAppSecret.
  ///
  /// In zh, this message translates to:
  /// **'弹弹play AppSecret'**
  String get settingsDandanAppSecret;

  /// No description provided for @settingsSecretsHint.
  ///
  /// In zh, this message translates to:
  /// **'Windows 会单独加密保存这些密钥。'**
  String get settingsSecretsHint;

  /// No description provided for @subStyleReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认样式'**
  String get subStyleReset;

  /// No description provided for @trayShow.
  ///
  /// In zh, this message translates to:
  /// **'显示主窗口'**
  String get trayShow;

  /// No description provided for @trayQuit.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get trayQuit;

  /// No description provided for @closeAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时要做什么？'**
  String get closeAskTitle;

  /// No description provided for @closeAskBody.
  ///
  /// In zh, this message translates to:
  /// **'最小化到托盘后，Seal Player 留在后台，点托盘图标可以回来。以后可以在 设置 > 常规 里更改。'**
  String get closeAskBody;

  /// No description provided for @closeToTray.
  ///
  /// In zh, this message translates to:
  /// **'最小化到托盘'**
  String get closeToTray;

  /// No description provided for @closeExit.
  ///
  /// In zh, this message translates to:
  /// **'退出程序'**
  String get closeExit;

  /// No description provided for @closeActionAsk.
  ///
  /// In zh, this message translates to:
  /// **'每次询问'**
  String get closeActionAsk;

  /// No description provided for @settingsCloseAction.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口时'**
  String get settingsCloseAction;

  /// No description provided for @settingsCloseActionHint.
  ///
  /// In zh, this message translates to:
  /// **'最小化到托盘时，正在播放的视频会先停止并保存进度。托盘图标只在选择“最小化到托盘”后显示。'**
  String get settingsCloseActionHint;

  /// No description provided for @liveNow.
  ///
  /// In zh, this message translates to:
  /// **'直播'**
  String get liveNow;

  /// No description provided for @livePreviousChannel.
  ///
  /// In zh, this message translates to:
  /// **'上一个频道'**
  String get livePreviousChannel;

  /// No description provided for @liveNextChannel.
  ///
  /// In zh, this message translates to:
  /// **'下一个频道'**
  String get liveNextChannel;

  /// No description provided for @liveChannels.
  ///
  /// In zh, this message translates to:
  /// **'频道'**
  String get liveChannels;

  /// No description provided for @liveEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这台服务器上没有直播频道。'**
  String get liveEmpty;

  /// No description provided for @settingsLive.
  ///
  /// In zh, this message translates to:
  /// **'直播'**
  String get settingsLive;

  /// No description provided for @settingsLiveDirect.
  ///
  /// In zh, this message translates to:
  /// **'直播使用直链'**
  String get settingsLiveDirect;

  /// No description provided for @settingsLiveDirectHint.
  ///
  /// In zh, this message translates to:
  /// **'频道有自己的直播地址（IPTV 源）时，播放器直接连接这个地址，不经过 Emby 服务器。频道放不出来时请关闭。'**
  String get settingsLiveDirectHint;

  /// No description provided for @settingsGeneral.
  ///
  /// In zh, this message translates to:
  /// **'常规'**
  String get settingsGeneral;

  /// No description provided for @settingsGroupApplication.
  ///
  /// In zh, this message translates to:
  /// **'通用'**
  String get settingsGroupApplication;

  /// No description provided for @settingsGroupPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放器'**
  String get settingsGroupPlayback;

  /// No description provided for @settingsNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络'**
  String get settingsNetwork;

  /// No description provided for @settingsTrakt.
  ///
  /// In zh, this message translates to:
  /// **'Trakt'**
  String get settingsTrakt;

  /// No description provided for @settingsBackup.
  ///
  /// In zh, this message translates to:
  /// **'备份与还原'**
  String get settingsBackup;

  /// No description provided for @settingsAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsAbout;

  /// No description provided for @settingsAudio.
  ///
  /// In zh, this message translates to:
  /// **'音频'**
  String get settingsAudio;

  /// No description provided for @settingsBrowse.
  ///
  /// In zh, this message translates to:
  /// **'浏览…'**
  String get settingsBrowse;

  /// No description provided for @settingsProxy.
  ///
  /// In zh, this message translates to:
  /// **'代理'**
  String get settingsProxy;

  /// No description provided for @proxyDirect.
  ///
  /// In zh, this message translates to:
  /// **'不使用代理'**
  String get proxyDirect;

  /// No description provided for @proxySystem.
  ///
  /// In zh, this message translates to:
  /// **'使用系统代理'**
  String get proxySystem;

  /// No description provided for @proxyManual.
  ///
  /// In zh, this message translates to:
  /// **'手动设置'**
  String get proxyManual;

  /// No description provided for @proxySystemNone.
  ///
  /// In zh, this message translates to:
  /// **'Windows 里现在没有开启代理，应用会直接连接。'**
  String get proxySystemNone;

  /// No description provided for @proxySystemFound.
  ///
  /// In zh, this message translates to:
  /// **'Windows 当前的代理：{server}'**
  String proxySystemFound(String server);

  /// No description provided for @proxyAddress.
  ///
  /// In zh, this message translates to:
  /// **'代理地址'**
  String get proxyAddress;

  /// No description provided for @proxyAddressInvalid.
  ///
  /// In zh, this message translates to:
  /// **'地址格式不对。请写成 主机:端口，例如 127.0.0.1:7890。'**
  String get proxyAddressInvalid;

  /// No description provided for @proxyEmby.
  ///
  /// In zh, this message translates to:
  /// **'Emby 服务器'**
  String get proxyEmby;

  /// No description provided for @proxyEmbyHint.
  ///
  /// In zh, this message translates to:
  /// **'包括接口、图片和视频流。'**
  String get proxyEmbyHint;

  /// No description provided for @proxyOthers.
  ///
  /// In zh, this message translates to:
  /// **'第三方服务'**
  String get proxyOthers;

  /// No description provided for @proxyOthersHint.
  ///
  /// In zh, this message translates to:
  /// **'Trakt、Simkl、WeTrakr、OpenSubtitles、ASSRT、弹弹play 和 WebDAV。'**
  String get proxyOthersHint;

  /// No description provided for @proxyHint.
  ///
  /// In zh, this message translates to:
  /// **'只支持 HTTP 代理，不支持 SOCKS。改动对之后的请求和下一次播放生效。'**
  String get proxyHint;

  /// No description provided for @settingsCertificates.
  ///
  /// In zh, this message translates to:
  /// **'证书'**
  String get settingsCertificates;

  /// No description provided for @certificatesIgnore.
  ///
  /// In zh, this message translates to:
  /// **'忽略此服务器的证书错误'**
  String get certificatesIgnore;

  /// No description provided for @serverProxyPrivate.
  ///
  /// In zh, this message translates to:
  /// **'内网地址也使用所选出口（本机回环除外）'**
  String get serverProxyPrivate;

  /// No description provided for @certificatesHint.
  ///
  /// In zh, this message translates to:
  /// **'只在服务器使用自签名证书时开启。'**
  String get certificatesHint;

  /// No description provided for @certificatesConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'忽略证书错误？'**
  String get certificatesConfirmTitle;

  /// No description provided for @certificatesConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'开启后，此服务器的各条线路将不再验证证书。别人可能冒充它并截获你的登录信息。其他服务器不受影响。'**
  String get certificatesConfirmBody;

  /// No description provided for @certificatesConfirm.
  ///
  /// In zh, this message translates to:
  /// **'仍然开启'**
  String get certificatesConfirm;

  /// No description provided for @traktHint.
  ///
  /// In zh, this message translates to:
  /// **'播放达到设定进度或手动标记已看时同步。关闭同步后会保留登录状态。'**
  String get traktHint;

  /// No description provided for @traktSignIn.
  ///
  /// In zh, this message translates to:
  /// **'登录 {service}'**
  String traktSignIn(String service);

  /// No description provided for @traktSignOut.
  ///
  /// In zh, this message translates to:
  /// **'退出登录'**
  String get traktSignOut;

  /// No description provided for @traktSignedIn.
  ///
  /// In zh, this message translates to:
  /// **'已登录 {service}'**
  String traktSignedIn(String service);

  /// No description provided for @traktSignedInAs.
  ///
  /// In zh, this message translates to:
  /// **'已登录：{name}'**
  String traktSignedInAs(String name);

  /// No description provided for @traktPending.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条观看记录等待同步'**
  String traktPending(int count);

  /// No description provided for @traktSyncNow.
  ///
  /// In zh, this message translates to:
  /// **'立即同步'**
  String get traktSyncNow;

  /// No description provided for @traktBrowserSignIn.
  ///
  /// In zh, this message translates to:
  /// **'用浏览器登录'**
  String get traktBrowserSignIn;

  /// No description provided for @traktDeviceSignIn.
  ///
  /// In zh, this message translates to:
  /// **'使用设备码'**
  String get traktDeviceSignIn;

  /// No description provided for @traktBrowserSteps.
  ///
  /// In zh, this message translates to:
  /// **'请在浏览器中完成登录，然后回到这个窗口。'**
  String get traktBrowserSteps;

  /// No description provided for @traktSignInUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法在浏览器中登录，请试试设备码。'**
  String get traktSignInUnavailable;

  /// No description provided for @traktRequesting.
  ///
  /// In zh, this message translates to:
  /// **'正在获取验证码…'**
  String get traktRequesting;

  /// No description provided for @traktSteps.
  ///
  /// In zh, this message translates to:
  /// **'在浏览器中打开下方网址，登录后输入验证码。'**
  String get traktSteps;

  /// No description provided for @traktOpenPage.
  ///
  /// In zh, this message translates to:
  /// **'打开网页'**
  String get traktOpenPage;

  /// No description provided for @traktCopyCode.
  ///
  /// In zh, this message translates to:
  /// **'复制验证码'**
  String get traktCopyCode;

  /// No description provided for @traktWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待你在网页上确认…'**
  String get traktWaiting;

  /// No description provided for @traktDenied.
  ///
  /// In zh, this message translates to:
  /// **'授权被拒绝，或这个验证码已失效。请重试。'**
  String get traktDenied;

  /// No description provided for @traktExpired.
  ///
  /// In zh, this message translates to:
  /// **'验证码已过期。请重试。'**
  String get traktExpired;

  /// No description provided for @traktBrowserTimeout.
  ///
  /// In zh, this message translates to:
  /// **'登录超时，请重试。'**
  String get traktBrowserTimeout;

  /// No description provided for @traktFailed.
  ///
  /// In zh, this message translates to:
  /// **'登录失败，请检查网络连接后重试。'**
  String get traktFailed;

  /// No description provided for @backupHint.
  ///
  /// In zh, this message translates to:
  /// **'备份包含所有服务器（含私密服务器）、登录信息、应用设置和服务密钥，不包含本机观看历史。'**
  String get backupHint;

  /// No description provided for @backupPassword.
  ///
  /// In zh, this message translates to:
  /// **'备份密码（选填）'**
  String get backupPassword;

  /// No description provided for @backupPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'设置密码后，备份会加密。还原时请在这里输入相同的密码。留空会让拿到备份的人看到登录信息和密钥。'**
  String get backupPasswordHint;

  /// No description provided for @backupLocal.
  ///
  /// In zh, this message translates to:
  /// **'本地文件'**
  String get backupLocal;

  /// No description provided for @backupSave.
  ///
  /// In zh, this message translates to:
  /// **'备份到文件…'**
  String get backupSave;

  /// No description provided for @backupRestoreFile.
  ///
  /// In zh, this message translates to:
  /// **'从文件还原…'**
  String get backupRestoreFile;

  /// No description provided for @backupSaved.
  ///
  /// In zh, this message translates to:
  /// **'已备份到 {path}'**
  String backupSaved(String path);

  /// No description provided for @backupUploaded.
  ///
  /// In zh, this message translates to:
  /// **'已上传到 WebDAV。'**
  String get backupUploaded;

  /// No description provided for @webdavHint.
  ///
  /// In zh, this message translates to:
  /// **'备份保存为这个文件夹里的 {file}，每次上传覆盖上一次的备份。'**
  String webdavHint(String file);

  /// No description provided for @webdavUrl.
  ///
  /// In zh, this message translates to:
  /// **'文件夹地址'**
  String get webdavUrl;

  /// No description provided for @webdavUser.
  ///
  /// In zh, this message translates to:
  /// **'用户名'**
  String get webdavUser;

  /// No description provided for @webdavPassword.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get webdavPassword;

  /// No description provided for @webdavInsecure.
  ///
  /// In zh, this message translates to:
  /// **'这个地址没有加密（http）。WebDAV 密码和备份内容会以明文传输。建议改用 https，或者给备份设置密码。'**
  String get webdavInsecure;

  /// No description provided for @webdavUpload.
  ///
  /// In zh, this message translates to:
  /// **'上传备份'**
  String get webdavUpload;

  /// No description provided for @webdavRestore.
  ///
  /// In zh, this message translates to:
  /// **'从 WebDAV 还原'**
  String get webdavRestore;

  /// No description provided for @restoreConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'还原这个备份？'**
  String get restoreConfirmTitle;

  /// No description provided for @restoreConfirmTime.
  ///
  /// In zh, this message translates to:
  /// **'备份时间：{time}'**
  String restoreConfirmTime(String time);

  /// No description provided for @restoreConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'还原会覆盖现有的服务器、设置和密钥，并删除被移除账号的本机观看历史。完成后回到首页。'**
  String get restoreConfirmBody;

  /// No description provided for @restoreAction.
  ///
  /// In zh, this message translates to:
  /// **'还原'**
  String get restoreAction;

  /// No description provided for @backupErrorPasswordNeeded.
  ///
  /// In zh, this message translates to:
  /// **'这个备份设了密码。请先填写备份密码，再还原一次。'**
  String get backupErrorPasswordNeeded;

  /// No description provided for @backupErrorWrongPassword.
  ///
  /// In zh, this message translates to:
  /// **'备份密码不对。请重新填写后再试。'**
  String get backupErrorWrongPassword;

  /// No description provided for @backupErrorInvalid.
  ///
  /// In zh, this message translates to:
  /// **'这不是 Seal Player 的备份文件，或者文件已损坏。'**
  String get backupErrorInvalid;

  /// No description provided for @backupErrorNewer.
  ///
  /// In zh, this message translates to:
  /// **'这个备份来自更新版本的 Seal Player。请先升级应用再还原。'**
  String get backupErrorNewer;

  /// No description provided for @backupErrorFile.
  ///
  /// In zh, this message translates to:
  /// **'无法读写这个文件。请换一个位置再试。'**
  String get backupErrorFile;

  /// No description provided for @backupErrorOther.
  ///
  /// In zh, this message translates to:
  /// **'操作失败。详细原因见日志（设置 > 关于）。'**
  String get backupErrorOther;

  /// No description provided for @webdavErrorAddress.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 地址不对。请写成 https://主机/文件夹。'**
  String get webdavErrorAddress;

  /// No description provided for @webdavErrorAuth.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 拒绝了访问。请检查用户名和密码。'**
  String get webdavErrorAuth;

  /// No description provided for @webdavErrorMissing.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 上没有找到备份文件。请先上传一次备份，或检查文件夹地址。'**
  String get webdavErrorMissing;

  /// No description provided for @webdavErrorStatus.
  ///
  /// In zh, this message translates to:
  /// **'WebDAV 返回了错误（{code}）。请检查文件夹地址。'**
  String webdavErrorStatus(int code);

  /// No description provided for @webdavErrorUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上 WebDAV 服务器。请检查地址和网络。'**
  String get webdavErrorUnreachable;

  /// No description provided for @aboutVersion.
  ///
  /// In zh, this message translates to:
  /// **'主程序版本：{version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutPlayer.
  ///
  /// In zh, this message translates to:
  /// **'播放器核心 MPV 版本：{version}'**
  String aboutPlayer(String version);

  /// No description provided for @aboutRevision.
  ///
  /// In zh, this message translates to:
  /// **'（{revision}）'**
  String aboutRevision(String revision);

  /// No description provided for @aboutProject.
  ///
  /// In zh, this message translates to:
  /// **'在 GitHub 上查看 Seal Player'**
  String get aboutProject;

  /// No description provided for @aboutUpdates.
  ///
  /// In zh, this message translates to:
  /// **'版本更新'**
  String get aboutUpdates;

  /// No description provided for @aboutStoreUpdates.
  ///
  /// In zh, this message translates to:
  /// **'更新由 Microsoft Store 管理'**
  String get aboutStoreUpdates;

  /// No description provided for @aboutOpenStore.
  ///
  /// In zh, this message translates to:
  /// **'打开 Microsoft Store'**
  String get aboutOpenStore;

  /// No description provided for @aboutStoreFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开 Microsoft Store。请从开始菜单打开商店并检查更新。'**
  String get aboutStoreFailed;

  /// No description provided for @aboutCheck.
  ///
  /// In zh, this message translates to:
  /// **'检查更新'**
  String get aboutCheck;

  /// No description provided for @aboutCheckingButton.
  ///
  /// In zh, this message translates to:
  /// **'正在检查…'**
  String get aboutCheckingButton;

  /// No description provided for @aboutChecking.
  ///
  /// In zh, this message translates to:
  /// **'正在检查更新…'**
  String get aboutChecking;

  /// No description provided for @aboutLatest.
  ///
  /// In zh, this message translates to:
  /// **'当前已是最新版本'**
  String get aboutLatest;

  /// No description provided for @aboutAvailable.
  ///
  /// In zh, this message translates to:
  /// **'检测到新版本 {version}（{page}）'**
  String aboutAvailable(String version, String page);

  /// No description provided for @aboutReleasePage.
  ///
  /// In zh, this message translates to:
  /// **'发布页面'**
  String get aboutReleasePage;

  /// No description provided for @updateNow.
  ///
  /// In zh, this message translates to:
  /// **'立即更新'**
  String get updateNow;

  /// No description provided for @updateLater.
  ///
  /// In zh, this message translates to:
  /// **'暂不更新'**
  String get updateLater;

  /// No description provided for @updateAvailableHint.
  ///
  /// In zh, this message translates to:
  /// **'更新后会保留你的服务器、设置和观看记录。'**
  String get updateAvailableHint;

  /// No description provided for @updateUnknownInstall.
  ///
  /// In zh, this message translates to:
  /// **'无法确认安装方式，请前往发布页面手动更新。'**
  String get updateUnknownInstall;

  /// No description provided for @updateNoAsset.
  ///
  /// In zh, this message translates to:
  /// **'未找到可验证的更新文件，请前往发布页面手动更新。'**
  String get updateNoAsset;

  /// No description provided for @updateDownload.
  ///
  /// In zh, this message translates to:
  /// **'正在下载 {version}'**
  String updateDownload(String version);

  /// No description provided for @updateDownloaded.
  ///
  /// In zh, this message translates to:
  /// **'{version} 已下载'**
  String updateDownloaded(String version);

  /// No description provided for @updateSaved.
  ///
  /// In zh, this message translates to:
  /// **'随时可以继续更新，下次启动时也会保留。'**
  String get updateSaved;

  /// No description provided for @updateProxy.
  ///
  /// In zh, this message translates to:
  /// **'下载跟随播放器的网络与代理设置。'**
  String get updateProxy;

  /// No description provided for @updateVerifying.
  ///
  /// In zh, this message translates to:
  /// **'正在校验更新文件…'**
  String get updateVerifying;

  /// No description provided for @updateInstalling.
  ///
  /// In zh, this message translates to:
  /// **'正在准备更新…'**
  String get updateInstalling;

  /// No description provided for @updateFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载未完成，请检查网络后重试。'**
  String get updateFailed;

  /// No description provided for @updateCancelled.
  ///
  /// In zh, this message translates to:
  /// **'已取消下载。'**
  String get updateCancelled;

  /// No description provided for @updateStorage.
  ///
  /// In zh, this message translates to:
  /// **'无法保存更新文件，请检查磁盘空间和写入权限后重试。'**
  String get updateStorage;

  /// No description provided for @updateNetworkChanged.
  ///
  /// In zh, this message translates to:
  /// **'网络或代理设置已更改，请重新下载。'**
  String get updateNetworkChanged;

  /// No description provided for @updateInvalid.
  ///
  /// In zh, this message translates to:
  /// **'更新文件校验失败，请重新下载。'**
  String get updateInvalid;

  /// No description provided for @updateLaunchFailed.
  ///
  /// In zh, this message translates to:
  /// **'未能打开安装程序，请重试或前往发布页面手动更新。'**
  String get updateLaunchFailed;

  /// No description provided for @updateBlocked.
  ///
  /// In zh, this message translates to:
  /// **'无法安全替换程序文件，请检查目录权限、文件占用和磁盘空间，或前往发布页面手动更新。'**
  String get updateBlocked;

  /// No description provided for @updateReady.
  ///
  /// In zh, this message translates to:
  /// **'新版本已下载'**
  String get updateReady;

  /// No description provided for @updateInstalled.
  ///
  /// In zh, this message translates to:
  /// **'安装版'**
  String get updateInstalled;

  /// No description provided for @updatePortable.
  ///
  /// In zh, this message translates to:
  /// **'便携版'**
  String get updatePortable;

  /// No description provided for @updateSetupPrompt.
  ///
  /// In zh, this message translates to:
  /// **'Seal Player {version} 已准备好。现在关闭播放器并打开安装程序吗？'**
  String updateSetupPrompt(String version);

  /// No description provided for @updateSetupDetail.
  ///
  /// In zh, this message translates to:
  /// **'安装程序会保留你的服务器、设置和观看记录。安装完成后，你可以从安装程序重新打开播放器。'**
  String get updateSetupDetail;

  /// No description provided for @updatePortablePrompt.
  ///
  /// In zh, this message translates to:
  /// **'Seal Player {version} 已准备好。现在关闭播放器并替换程序文件吗？'**
  String updatePortablePrompt(String version);

  /// No description provided for @updatePortableDetail.
  ///
  /// In zh, this message translates to:
  /// **'更新助手会替换程序文件并重新打开播放器。你的服务器、设置和观看记录都会保留在原处。'**
  String get updatePortableDetail;

  /// No description provided for @updatePortableWarning.
  ///
  /// In zh, this message translates to:
  /// **'替换失败时会保留旧版本。更新期间请不要关闭电脑。'**
  String get updatePortableWarning;

  /// No description provided for @updateActivePlayback.
  ///
  /// In zh, this message translates to:
  /// **'更新会停止当前播放并保存进度。'**
  String get updateActivePlayback;

  /// No description provided for @updateActiveDownloads.
  ///
  /// In zh, this message translates to:
  /// **'更新会暂停离线下载，之后可手动继续。'**
  String get updateActiveDownloads;

  /// No description provided for @updateActiveRoom.
  ///
  /// In zh, this message translates to:
  /// **'更新会退出当前的一起看房间。'**
  String get updateActiveRoom;

  /// No description provided for @updateBusy.
  ///
  /// In zh, this message translates to:
  /// **'还有任务正在处理，请稍后重试。'**
  String get updateBusy;

  /// No description provided for @updateEstimating.
  ///
  /// In zh, this message translates to:
  /// **'正在估算剩余时间…'**
  String get updateEstimating;

  /// No description provided for @aboutCheckUnknown.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法确认是否有新版本'**
  String get aboutCheckUnknown;

  /// No description provided for @aboutCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'检查更新失败，请检查网络后重试。'**
  String get aboutCheckFailed;

  /// No description provided for @aboutChanges.
  ///
  /// In zh, this message translates to:
  /// **'更新日志'**
  String get aboutChanges;

  /// No description provided for @aboutChangesLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载更新说明…'**
  String get aboutChangesLoading;

  /// No description provided for @aboutChangesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这个版本没有发布更新说明。'**
  String get aboutChangesEmpty;

  /// No description provided for @aboutChangesFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法加载更新说明，请稍后重试。'**
  String get aboutChangesFailed;

  /// No description provided for @aboutVisitReleases.
  ///
  /// In zh, this message translates to:
  /// **'前往更新发布页面'**
  String get aboutVisitReleases;

  /// No description provided for @settingsLogs.
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get settingsLogs;

  /// No description provided for @settingsLogsHint.
  ///
  /// In zh, this message translates to:
  /// **'日志已隐藏登录信息和密码。反馈问题时请附上最新的日志文件。'**
  String get settingsLogsHint;

  /// No description provided for @settingsCache.
  ///
  /// In zh, this message translates to:
  /// **'缓存'**
  String get settingsCache;

  /// No description provided for @settingsClearCache.
  ///
  /// In zh, this message translates to:
  /// **'清空缓存'**
  String get settingsClearCache;

  /// No description provided for @settingsLicenses.
  ///
  /// In zh, this message translates to:
  /// **'许可证'**
  String get settingsLicenses;

  /// No description provided for @settingsLicensesHint.
  ///
  /// In zh, this message translates to:
  /// **'Seal Player 是以 GNU GPLv3 发布的自由软件（GPL-3.0-only，不含“或更高版本”）。使用小米 MiSans 字体、mpv、FFmpeg 和 Vulkan Loader；许可全文与源码地址见许可列表。'**
  String get settingsLicensesHint;

  /// No description provided for @settingsViewLicenses.
  ///
  /// In zh, this message translates to:
  /// **'许可证与源码'**
  String get settingsViewLicenses;

  /// No description provided for @settingsLicensesFlutter.
  ///
  /// In zh, this message translates to:
  /// **'Flutter 与依赖包的许可证（{count}）'**
  String settingsLicensesFlutter(int count);

  /// No description provided for @traktNeedsClientId.
  ///
  /// In zh, this message translates to:
  /// **'此版本暂时无法登录 Trakt。'**
  String get traktNeedsClientId;

  /// No description provided for @roomPlaybackFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法播放这部影片，请重试或切换线路。'**
  String get roomPlaybackFailed;

  /// No description provided for @watchTogether.
  ///
  /// In zh, this message translates to:
  /// **'一起看'**
  String get watchTogether;

  /// No description provided for @beaconLinkRoom.
  ///
  /// In zh, this message translates to:
  /// **'已连接房间'**
  String get beaconLinkRoom;

  /// No description provided for @beaconLinkReady.
  ///
  /// In zh, this message translates to:
  /// **'已连接服务器，尚未加入房间'**
  String get beaconLinkReady;

  /// No description provided for @beaconLinkDown.
  ///
  /// In zh, this message translates to:
  /// **'未连接或连接已断开'**
  String get beaconLinkDown;

  /// No description provided for @roomVersionMissing.
  ///
  /// In zh, this message translates to:
  /// **'找不到房间里选的版本，请从下方选择其他版本。'**
  String get roomVersionMissing;

  /// No description provided for @versionNumber.
  ///
  /// In zh, this message translates to:
  /// **'版本 {number}'**
  String versionNumber(Object number);

  /// No description provided for @roomConfirmSite.
  ///
  /// In zh, this message translates to:
  /// **'请确认登录网站'**
  String get roomConfirmSite;

  /// No description provided for @roomSite.
  ///
  /// In zh, this message translates to:
  /// **'一起看网站'**
  String get roomSite;

  /// No description provided for @roomSignInHere.
  ///
  /// In zh, this message translates to:
  /// **'你将在这里登录'**
  String get roomSignInHere;

  /// No description provided for @roomGrantAccess.
  ///
  /// In zh, this message translates to:
  /// **'登录后允许播放器访问'**
  String get roomGrantAccess;

  /// No description provided for @roomContinueBrowser.
  ///
  /// In zh, this message translates to:
  /// **'在浏览器中继续'**
  String get roomContinueBrowser;

  /// No description provided for @roomSwitchSite.
  ///
  /// In zh, this message translates to:
  /// **'切换一起看网站'**
  String get roomSwitchSite;

  /// No description provided for @roomSwitchSitePrompt.
  ///
  /// In zh, this message translates to:
  /// **'要退出 {currentSite}，改到以下网站登录吗？\n\n{site}\n房间码 {code}'**
  String roomSwitchSitePrompt(Object currentSite, Object site, Object code);

  /// No description provided for @roomSwitchConfirm.
  ///
  /// In zh, this message translates to:
  /// **'退出并切换'**
  String get roomSwitchConfirm;

  /// No description provided for @roomSiteAddress.
  ///
  /// In zh, this message translates to:
  /// **'同步服务器地址'**
  String get roomSiteAddress;

  /// No description provided for @roomAppId.
  ///
  /// In zh, this message translates to:
  /// **'应用编号（App ID）'**
  String get roomAppId;

  /// No description provided for @roomAccountService.
  ///
  /// In zh, this message translates to:
  /// **'账号与服务'**
  String get roomAccountService;

  /// No description provided for @roomServiceHint.
  ///
  /// In zh, this message translates to:
  /// **'更改服务器或应用编号后，下次登录时生效。'**
  String get roomServiceHint;

  /// No description provided for @roomSignOutHint.
  ///
  /// In zh, this message translates to:
  /// **'请先在「一起看」面板离开房间，再退出登录。'**
  String get roomSignOutHint;

  /// No description provided for @roomChangeServer.
  ///
  /// In zh, this message translates to:
  /// **'更改服务器'**
  String get roomChangeServer;

  /// No description provided for @roomRestoreDefaults.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get roomRestoreDefaults;

  /// No description provided for @roomSyncSettings.
  ///
  /// In zh, this message translates to:
  /// **'同步策略'**
  String get roomSyncSettings;

  /// No description provided for @roomTolerance.
  ///
  /// In zh, this message translates to:
  /// **'允许偏差 · {seconds} 秒'**
  String roomTolerance(int seconds);

  /// No description provided for @roomToleranceHint.
  ///
  /// In zh, this message translates to:
  /// **'与主播放器相差在这个范围内时，不会开始调速或跳转。'**
  String get roomToleranceHint;

  /// No description provided for @roomSyncSmooth.
  ///
  /// In zh, this message translates to:
  /// **'平滑倍速追赶（推荐）'**
  String get roomSyncSmooth;

  /// No description provided for @roomSyncSmoothHint.
  ///
  /// In zh, this message translates to:
  /// **'落后时稍微加速，领先时稍微放慢，差得太远时直接跳转。'**
  String get roomSyncSmoothHint;

  /// No description provided for @roomSyncJump.
  ///
  /// In zh, this message translates to:
  /// **'直接跳转对齐'**
  String get roomSyncJump;

  /// No description provided for @roomSyncJumpHint.
  ///
  /// In zh, this message translates to:
  /// **'超出允许偏差时，直接跳到主播放器的进度。'**
  String get roomSyncJumpHint;

  /// No description provided for @roomSyncPlayPause.
  ///
  /// In zh, this message translates to:
  /// **'仅同步播放与暂停'**
  String get roomSyncPlayPause;

  /// No description provided for @roomSyncPlayPauseHint.
  ///
  /// In zh, this message translates to:
  /// **'跟随主播放器换片、播放和暂停。想跟上进度时，在「一起看」面板点「对齐进度」。'**
  String get roomSyncPlayPauseHint;

  /// No description provided for @roomAlign.
  ///
  /// In zh, this message translates to:
  /// **'对齐进度'**
  String get roomAlign;

  /// No description provided for @roomBrowserLogin.
  ///
  /// In zh, this message translates to:
  /// **'在浏览器中登录'**
  String get roomBrowserLogin;

  /// No description provided for @roomBufferPolicy.
  ///
  /// In zh, this message translates to:
  /// **'有人卡顿时怎么办'**
  String get roomBufferPolicy;

  /// No description provided for @roomSeparate.
  ///
  /// In zh, this message translates to:
  /// **'各自缓冲'**
  String get roomSeparate;

  /// No description provided for @roomWaitAll.
  ///
  /// In zh, this message translates to:
  /// **'等待所有人'**
  String get roomWaitAll;

  /// No description provided for @roomHostDecides.
  ///
  /// In zh, this message translates to:
  /// **'房主决定'**
  String get roomHostDecides;

  /// No description provided for @roomPassword.
  ///
  /// In zh, this message translates to:
  /// **'房间密码（可选）'**
  String get roomPassword;

  /// No description provided for @roomCreate.
  ///
  /// In zh, this message translates to:
  /// **'创建 Emby 房间并播放'**
  String get roomCreate;

  /// No description provided for @roomInvitationHint.
  ///
  /// In zh, this message translates to:
  /// **'房间码或邀请链接'**
  String get roomInvitationHint;

  /// No description provided for @roomInvite.
  ///
  /// In zh, this message translates to:
  /// **'邀请'**
  String get roomInvite;

  /// No description provided for @roomSingleInvite.
  ///
  /// In zh, this message translates to:
  /// **'一次性邀请'**
  String get roomSingleInvite;

  /// No description provided for @roomJoin.
  ///
  /// In zh, this message translates to:
  /// **'加入房间'**
  String get roomJoin;

  /// No description provided for @roomSwitchInvite.
  ///
  /// In zh, this message translates to:
  /// **'切换到邀请中的网站'**
  String get roomSwitchInvite;

  /// No description provided for @roomWaitApproval.
  ///
  /// In zh, this message translates to:
  /// **'正在等房主同意。申请号 {number}，可发给房主核对。'**
  String roomWaitApproval(Object number);

  /// No description provided for @roomExportTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出连接诊断'**
  String get roomExportTitle;

  /// No description provided for @roomSaveFile.
  ///
  /// In zh, this message translates to:
  /// **'保存诊断文件'**
  String get roomSaveFile;

  /// No description provided for @roomPending.
  ///
  /// In zh, this message translates to:
  /// **'等待测量'**
  String get roomPending;

  /// No description provided for @roomDiagnostics.
  ///
  /// In zh, this message translates to:
  /// **'连接诊断'**
  String get roomDiagnostics;

  /// No description provided for @roomConnection.
  ///
  /// In zh, this message translates to:
  /// **'连接状态：{transport}'**
  String roomConnection(Object transport);

  /// No description provided for @roomHttpOnly.
  ///
  /// In zh, this message translates to:
  /// **'只用备用连接'**
  String get roomHttpOnly;

  /// No description provided for @roomReconnects.
  ///
  /// In zh, this message translates to:
  /// **'重新连接 {reconnects} 次 · 切换备用连接 {downgrades} 次'**
  String roomReconnects(Object reconnects, Object downgrades);

  /// No description provided for @roomRetries.
  ///
  /// In zh, this message translates to:
  /// **'切回主连接失败 {upgradeFailures} 次 · 重新发送 {retries} 次'**
  String roomRetries(Object upgradeFailures, Object retries);

  /// No description provided for @roomTiming.
  ///
  /// In zh, this message translates to:
  /// **'已核对时间 {clockSamples} / 3 次 · 最短响应时间 {time}'**
  String roomTiming(Object clockSamples, Object time);

  /// No description provided for @roomDelay.
  ///
  /// In zh, this message translates to:
  /// **'上次同步延迟 {delay}'**
  String roomDelay(Object delay);

  /// No description provided for @roomEvents.
  ///
  /// In zh, this message translates to:
  /// **'已同步 {applied} 次 · 调整进度 {corrections} 次'**
  String roomEvents(Object applied, Object corrections);

  /// No description provided for @roomExport.
  ///
  /// In zh, this message translates to:
  /// **'导出诊断'**
  String get roomExport;

  /// No description provided for @roomSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存诊断文件'**
  String get roomSaved;

  /// No description provided for @roomCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制房间码'**
  String get roomCopy;

  /// No description provided for @roomReconnect.
  ///
  /// In zh, this message translates to:
  /// **'连接断开了，正在重新连接…'**
  String get roomReconnect;

  /// No description provided for @roomRetryNow.
  ///
  /// In zh, this message translates to:
  /// **'立即重试'**
  String get roomRetryNow;

  /// No description provided for @roomChooseLead.
  ///
  /// In zh, this message translates to:
  /// **'请选择主播放器，大家会跟着它的进度看。'**
  String get roomChooseLead;

  /// No description provided for @roomWaitLead.
  ///
  /// In zh, this message translates to:
  /// **'正在等房主选择主播放器。'**
  String get roomWaitLead;

  /// No description provided for @roomLeadOffline.
  ///
  /// In zh, this message translates to:
  /// **'主播放器已离线。可以等它回来，也可以请房主换一台。'**
  String get roomLeadOffline;

  /// No description provided for @roomLeading.
  ///
  /// In zh, this message translates to:
  /// **'这台设备是主播放器，大家会跟着你的进度看。'**
  String get roomLeading;

  /// No description provided for @roomWaitSync.
  ///
  /// In zh, this message translates to:
  /// **'正在等主播放器同步进度…'**
  String get roomWaitSync;

  /// No description provided for @roomFollowing.
  ///
  /// In zh, this message translates to:
  /// **'正在跟随主播放器。'**
  String get roomFollowing;

  /// No description provided for @roomFallback.
  ///
  /// In zh, this message translates to:
  /// **'已切换到备用连接，仍可一起看。网络恢复后会自动切回。'**
  String get roomFallback;

  /// No description provided for @roomRenew.
  ///
  /// In zh, this message translates to:
  /// **'登录即将过期，点此重新登录'**
  String get roomRenew;

  /// No description provided for @roomShareHint.
  ///
  /// In zh, this message translates to:
  /// **'播放一部影片，再从播放器顶部的「一起看」面板分享给大家。'**
  String get roomShareHint;

  /// No description provided for @roomWaitVideo.
  ///
  /// In zh, this message translates to:
  /// **'正在等大家选片。'**
  String get roomWaitVideo;

  /// No description provided for @roomSharePlay.
  ///
  /// In zh, this message translates to:
  /// **'分享并播放 {title}'**
  String roomSharePlay(Object title);

  /// No description provided for @roomAcceptSeek.
  ///
  /// In zh, this message translates to:
  /// **'接受跳转至 {position}'**
  String roomAcceptSeek(Object position);

  /// No description provided for @roomAcceptPause.
  ///
  /// In zh, this message translates to:
  /// **'接受暂停请求'**
  String get roomAcceptPause;

  /// No description provided for @roomAcceptPlay.
  ///
  /// In zh, this message translates to:
  /// **'接受播放请求'**
  String get roomAcceptPlay;

  /// No description provided for @roomWaitBuffer.
  ///
  /// In zh, this message translates to:
  /// **'有 {buffering} 台设备还在缓冲，等大家准备好再继续。'**
  String roomWaitBuffer(int buffering);

  /// No description provided for @roomHostBuffer.
  ///
  /// In zh, this message translates to:
  /// **'{buffering} 台设备正在缓冲，由房主决定是否暂停。'**
  String roomHostBuffer(int buffering);

  /// No description provided for @roomContinueBuffer.
  ///
  /// In zh, this message translates to:
  /// **'有 {buffering} 台设备正在缓冲，其他人可以继续看。'**
  String roomContinueBuffer(int buffering);

  /// No description provided for @roomHold.
  ///
  /// In zh, this message translates to:
  /// **'保持暂停'**
  String get roomHold;

  /// No description provided for @roomLeave.
  ///
  /// In zh, this message translates to:
  /// **'离开房间'**
  String get roomLeave;

  /// No description provided for @roomCloseConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认解散所有人的房间'**
  String get roomCloseConfirm;

  /// No description provided for @roomClose.
  ///
  /// In zh, this message translates to:
  /// **'解散房间'**
  String get roomClose;

  /// No description provided for @roomMissingAccount.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的账号。请在服务器设置中登录房主使用的 Emby 服务器。'**
  String get roomMissingAccount;

  /// No description provided for @roomChooseAccount.
  ///
  /// In zh, this message translates to:
  /// **'已选好 Emby 影片，请选择播放账号。'**
  String get roomChooseAccount;

  /// No description provided for @roomAccount.
  ///
  /// In zh, this message translates to:
  /// **'Emby 账号'**
  String get roomAccount;

  /// No description provided for @roomRoute.
  ///
  /// In zh, this message translates to:
  /// **'当前线路'**
  String get roomRoute;

  /// No description provided for @roomMatch.
  ///
  /// In zh, this message translates to:
  /// **'匹配并播放'**
  String get roomMatch;

  /// No description provided for @roomSyncPlay.
  ///
  /// In zh, this message translates to:
  /// **'同步播放'**
  String get roomSyncPlay;

  /// No description provided for @roomOtherVersions.
  ///
  /// In zh, this message translates to:
  /// **'其他版本'**
  String get roomOtherVersions;

  /// No description provided for @roomOnlinePlay.
  ///
  /// In zh, this message translates to:
  /// **'在线播放'**
  String get roomOnlinePlay;

  /// No description provided for @roomDownloadDiffers.
  ///
  /// In zh, this message translates to:
  /// **'下载的版本或时长与房间不一致，画面可能不同步。请确认后选择。'**
  String get roomDownloadDiffers;

  /// No description provided for @roomDownloadMissing.
  ///
  /// In zh, this message translates to:
  /// **'本地文件缺失或无法读取，请重新下载或选择在线播放。'**
  String get roomDownloadMissing;

  /// No description provided for @roomDownloadIdentity.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法确认下载的版本，请连接原 Emby 服务器后重试。仍可单独离线播放。'**
  String get roomDownloadIdentity;

  /// No description provided for @roomDownloadHidden.
  ///
  /// In zh, this message translates to:
  /// **'一起看无法访问这份下载。请确认原账号可见，再试一次。'**
  String get roomDownloadHidden;

  /// No description provided for @roomThisDevice.
  ///
  /// In zh, this message translates to:
  /// **'本机'**
  String get roomThisDevice;

  /// No description provided for @roomWeb.
  ///
  /// In zh, this message translates to:
  /// **'网页'**
  String get roomWeb;

  /// No description provided for @roomPlayer.
  ///
  /// In zh, this message translates to:
  /// **'播放器'**
  String get roomPlayer;

  /// No description provided for @roomOffline.
  ///
  /// In zh, this message translates to:
  /// **'离线'**
  String get roomOffline;

  /// No description provided for @roomLoading.
  ///
  /// In zh, this message translates to:
  /// **'载入中'**
  String get roomLoading;

  /// No description provided for @roomReady.
  ///
  /// In zh, this message translates to:
  /// **'就绪'**
  String get roomReady;

  /// No description provided for @roomNoVideo.
  ///
  /// In zh, this message translates to:
  /// **'还没找到片源'**
  String get roomNoVideo;

  /// No description provided for @roomBufferSeconds.
  ///
  /// In zh, this message translates to:
  /// **'已缓冲 {seconds} 秒'**
  String roomBufferSeconds(int seconds);

  /// No description provided for @roomOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线'**
  String get roomOnline;

  /// No description provided for @roomLead.
  ///
  /// In zh, this message translates to:
  /// **'主播放器'**
  String get roomLead;

  /// No description provided for @roomMakeLead.
  ///
  /// In zh, this message translates to:
  /// **'设为主播放器'**
  String get roomMakeLead;

  /// No description provided for @roomErrorInvalidAddress.
  ///
  /// In zh, this message translates to:
  /// **'请填写一起看网站的首页地址，例如 https://beacon.example.com。'**
  String get roomErrorInvalidAddress;

  /// No description provided for @roomErrorWebOnly.
  ///
  /// In zh, this message translates to:
  /// **'这个网站只支持网页登录，请联系管理员开通播放器登录。'**
  String get roomErrorWebOnly;

  /// No description provided for @roomErrorNativeId.
  ///
  /// In zh, this message translates to:
  /// **'请在设置的「一起看」中核对服务器地址和应用编号。'**
  String get roomErrorNativeId;

  /// No description provided for @roomErrorLoginChanged.
  ///
  /// In zh, this message translates to:
  /// **'网站的登录方式有变，请离开房间后重新登录。'**
  String get roomErrorLoginChanged;

  /// No description provided for @roomErrorInvalidIssuer.
  ///
  /// In zh, this message translates to:
  /// **'登录网站和之前确认的不一致。请核对网址，或联系网站管理员。'**
  String get roomErrorInvalidIssuer;

  /// No description provided for @roomErrorPortBusy.
  ///
  /// In zh, this message translates to:
  /// **'播放器暂时无法接收登录结果。请关闭其他登录窗口，稍后再试。'**
  String get roomErrorPortBusy;

  /// No description provided for @roomErrorTimeout.
  ///
  /// In zh, this message translates to:
  /// **'登录还没完成，请重试并在浏览器中确认登录。'**
  String get roomErrorTimeout;

  /// No description provided for @roomErrorInvalidAccess.
  ///
  /// In zh, this message translates to:
  /// **'登录已过期，请重新登录。'**
  String get roomErrorInvalidAccess;

  /// No description provided for @roomErrorLeaveFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先离开当前房间。'**
  String get roomErrorLeaveFirst;

  /// No description provided for @roomErrorAccountRestricted.
  ///
  /// In zh, this message translates to:
  /// **'这个账号暂时无法使用一起看，请联系网站管理员。'**
  String get roomErrorAccountRestricted;

  /// No description provided for @roomErrorApiScope.
  ///
  /// In zh, this message translates to:
  /// **'这个账号还不能在播放器里使用一起看。请联系网站管理员开通后重新登录。'**
  String get roomErrorApiScope;

  /// No description provided for @roomErrorInvalidSession.
  ///
  /// In zh, this message translates to:
  /// **'这台设备已离开房间。若房间仍在，请重新加入。'**
  String get roomErrorInvalidSession;

  /// No description provided for @roomErrorInvalidCode.
  ///
  /// In zh, this message translates to:
  /// **'请输入八位房间码或邀请链接。'**
  String get roomErrorInvalidCode;

  /// No description provided for @roomErrorDifferentInstance.
  ///
  /// In zh, this message translates to:
  /// **'邀请来自另一个网站，请切换到邀请中的网站后再加入。'**
  String get roomErrorDifferentInstance;

  /// No description provided for @roomErrorInvalidPassword.
  ///
  /// In zh, this message translates to:
  /// **'这个房间需要密码，请向房主确认后再输入。'**
  String get roomErrorInvalidPassword;

  /// No description provided for @roomErrorInvalidInvite.
  ///
  /// In zh, this message translates to:
  /// **'一次性邀请无效或已过期，请向房主索取新链接。'**
  String get roomErrorInvalidInvite;

  /// No description provided for @roomErrorUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法连接一起看服务，请检查网络后重试。'**
  String get roomErrorUnavailable;

  /// No description provided for @roomErrorDeniedJoin.
  ///
  /// In zh, this message translates to:
  /// **'这次申请没有通过，请联系房主。'**
  String get roomErrorDeniedJoin;

  /// No description provided for @roomErrorRetryApproval.
  ///
  /// In zh, this message translates to:
  /// **'刚才断开了连接，正在重新查看审批结果。'**
  String get roomErrorRetryApproval;

  /// No description provided for @roomErrorRequestClosed.
  ///
  /// In zh, this message translates to:
  /// **'申请已失效，请重新加入。'**
  String get roomErrorRequestClosed;

  /// No description provided for @roomErrorExport.
  ///
  /// In zh, this message translates to:
  /// **'保存诊断文件失败，请重试。'**
  String get roomErrorExport;

  /// No description provided for @roomErrorLocked.
  ///
  /// In zh, this message translates to:
  /// **'房间已锁定，请联系房主解锁。'**
  String get roomErrorLocked;

  /// No description provided for @roomErrorRoomFull.
  ///
  /// In zh, this message translates to:
  /// **'房间人数或设备已满，请稍后再加入。'**
  String get roomErrorRoomFull;

  /// No description provided for @roomErrorNotFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到房间或入房申请，请核对房间码后重新加入。'**
  String get roomErrorNotFound;

  /// No description provided for @roomErrorForbidden.
  ///
  /// In zh, this message translates to:
  /// **'你没有这项权限，请联系房主。'**
  String get roomErrorForbidden;

  /// No description provided for @roomErrorOwnerRequired.
  ///
  /// In zh, this message translates to:
  /// **'请先转让房主或解散房间。'**
  String get roomErrorOwnerRequired;

  /// No description provided for @roomErrorMissingServer.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法确认是哪台 Emby 服务器，请检查所选账号和线路。'**
  String get roomErrorMissingServer;

  /// No description provided for @roomErrorWrongServer.
  ///
  /// In zh, this message translates to:
  /// **'请回到房间，选择同一台 Emby 服务器上的账号。'**
  String get roomErrorWrongServer;

  /// No description provided for @roomErrorNoMedia.
  ///
  /// In zh, this message translates to:
  /// **'这个账号无法播放这部影片。请换用同一台服务器上的其他账号，或请房主换片。'**
  String get roomErrorNoMedia;

  /// No description provided for @roomErrorUnsupportedRoom.
  ///
  /// In zh, this message translates to:
  /// **'播放器暂时只能一起看 Emby 影片。请加入选片方式为「同一 Emby 服务器」的房间。'**
  String get roomErrorUnsupportedRoom;

  /// No description provided for @roomErrorUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'这个网站暂时无法连接播放器，请核对网址或联系网站管理员。'**
  String get roomErrorUnsupported;

  /// No description provided for @roomErrorStorage.
  ///
  /// In zh, this message translates to:
  /// **'无法在这台设备上保存登录信息，请稍后重试。'**
  String get roomErrorStorage;

  /// No description provided for @roomErrorRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'操作过于频繁，请稍后重试。'**
  String get roomErrorRateLimited;

  /// No description provided for @roomErrorStaleSource.
  ///
  /// In zh, this message translates to:
  /// **'房间已更新，请重新选择。'**
  String get roomErrorStaleSource;

  /// No description provided for @roomErrorFailed.
  ///
  /// In zh, this message translates to:
  /// **'这次操作没能完成，请稍后再试。'**
  String get roomErrorFailed;

  /// No description provided for @playSeparator.
  ///
  /// In zh, this message translates to:
  /// **'：'**
  String get playSeparator;

  /// No description provided for @detailCached.
  ///
  /// In zh, this message translates to:
  /// **'未能更新详情，仍显示已有资料。'**
  String get detailCached;

  /// No description provided for @detailSourceFailed.
  ///
  /// In zh, this message translates to:
  /// **'未能载入片源信息。'**
  String get detailSourceFailed;

  /// No description provided for @trackSelected.
  ///
  /// In zh, this message translates to:
  /// **'当前选择'**
  String get trackSelected;

  /// No description provided for @trackType.
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get trackType;

  /// No description provided for @trackIndex.
  ///
  /// In zh, this message translates to:
  /// **'索引'**
  String get trackIndex;

  /// No description provided for @trackDisplayTitle.
  ///
  /// In zh, this message translates to:
  /// **'显示标题'**
  String get trackDisplayTitle;

  /// No description provided for @trackDisplayLanguage.
  ///
  /// In zh, this message translates to:
  /// **'显示语言'**
  String get trackDisplayLanguage;

  /// No description provided for @trackCodec.
  ///
  /// In zh, this message translates to:
  /// **'编码器'**
  String get trackCodec;

  /// No description provided for @trackBitrate.
  ///
  /// In zh, this message translates to:
  /// **'码率'**
  String get trackBitrate;

  /// No description provided for @trackDynamicRange.
  ///
  /// In zh, this message translates to:
  /// **'动态范围'**
  String get trackDynamicRange;

  /// No description provided for @trackBitDepth.
  ///
  /// In zh, this message translates to:
  /// **'位深度'**
  String get trackBitDepth;

  /// No description provided for @trackPixelFormat.
  ///
  /// In zh, this message translates to:
  /// **'像素格式'**
  String get trackPixelFormat;

  /// No description provided for @trackWidth.
  ///
  /// In zh, this message translates to:
  /// **'宽度'**
  String get trackWidth;

  /// No description provided for @trackHeight.
  ///
  /// In zh, this message translates to:
  /// **'高度'**
  String get trackHeight;

  /// No description provided for @trackAspectRatio.
  ///
  /// In zh, this message translates to:
  /// **'长宽比'**
  String get trackAspectRatio;

  /// No description provided for @trackFrameRate.
  ///
  /// In zh, this message translates to:
  /// **'帧率'**
  String get trackFrameRate;

  /// No description provided for @trackProfile.
  ///
  /// In zh, this message translates to:
  /// **'配置'**
  String get trackProfile;

  /// No description provided for @trackVideoType.
  ///
  /// In zh, this message translates to:
  /// **'视频类型'**
  String get trackVideoType;

  /// No description provided for @trackColorSpace.
  ///
  /// In zh, this message translates to:
  /// **'色彩空间'**
  String get trackColorSpace;

  /// No description provided for @trackTransfer.
  ///
  /// In zh, this message translates to:
  /// **'传递特性'**
  String get trackTransfer;

  /// No description provided for @trackPrimaries.
  ///
  /// In zh, this message translates to:
  /// **'原色'**
  String get trackPrimaries;

  /// No description provided for @trackChannels.
  ///
  /// In zh, this message translates to:
  /// **'声道数'**
  String get trackChannels;

  /// No description provided for @defaultLabel.
  ///
  /// In zh, this message translates to:
  /// **'默认'**
  String get defaultLabel;

  /// No description provided for @trackExternal.
  ///
  /// In zh, this message translates to:
  /// **'外部'**
  String get trackExternal;

  /// No description provided for @trackForced.
  ///
  /// In zh, this message translates to:
  /// **'强制'**
  String get trackForced;

  /// No description provided for @removeContinueFailed.
  ///
  /// In zh, this message translates to:
  /// **'移除失败'**
  String get removeContinueFailed;

  /// No description provided for @removeContinue.
  ///
  /// In zh, this message translates to:
  /// **'从继续观看中移除'**
  String get removeContinue;

  /// No description provided for @removedContinue.
  ///
  /// In zh, this message translates to:
  /// **'已从继续观看中移除'**
  String get removedContinue;

  /// No description provided for @directLink.
  ///
  /// In zh, this message translates to:
  /// **'播放直链'**
  String get directLink;

  /// No description provided for @directLinkHint.
  ///
  /// In zh, this message translates to:
  /// **'可在外部播放器中打开这个版本。默认只显示地址来源。'**
  String get directLinkHint;

  /// No description provided for @copied.
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get copied;

  /// No description provided for @copy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get copy;

  /// No description provided for @directLinkWarning.
  ///
  /// In zh, this message translates to:
  /// **'拿到链接的人可以直接播放，无需登录。服务器地址或登录信息变更后，链接可能失效。'**
  String get directLinkWarning;

  /// No description provided for @hide.
  ///
  /// In zh, this message translates to:
  /// **'隐藏'**
  String get hide;

  /// No description provided for @show.
  ///
  /// In zh, this message translates to:
  /// **'显示'**
  String get show;

  /// No description provided for @chapterNumber.
  ///
  /// In zh, this message translates to:
  /// **'章节 {number}'**
  String chapterNumber(Object number);

  /// No description provided for @director.
  ///
  /// In zh, this message translates to:
  /// **'导演'**
  String get director;

  /// No description provided for @writer.
  ///
  /// In zh, this message translates to:
  /// **'编剧'**
  String get writer;

  /// No description provided for @producer.
  ///
  /// In zh, this message translates to:
  /// **'制片'**
  String get producer;

  /// No description provided for @castCrew.
  ///
  /// In zh, this message translates to:
  /// **'演职员'**
  String get castCrew;

  /// No description provided for @studios.
  ///
  /// In zh, this message translates to:
  /// **'工作室'**
  String get studios;

  /// No description provided for @linkFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开链接'**
  String get linkFailed;

  /// No description provided for @externalLinks.
  ///
  /// In zh, this message translates to:
  /// **'外部链接'**
  String get externalLinks;

  /// No description provided for @episodeMissing.
  ///
  /// In zh, this message translates to:
  /// **'找不到第 {number} 集。'**
  String episodeMissing(Object number);

  /// No description provided for @ok.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get ok;

  /// No description provided for @seasonCount.
  ///
  /// In zh, this message translates to:
  /// **'季 ({count})'**
  String seasonCount(int count);

  /// No description provided for @seasonsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这部剧还没有季。'**
  String get seasonsEmpty;

  /// No description provided for @seasonEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这一季还没有剧集。'**
  String get seasonEmpty;

  /// No description provided for @backToSeasons.
  ///
  /// In zh, this message translates to:
  /// **'返回季列表'**
  String get backToSeasons;

  /// No description provided for @jumpToEpisode.
  ///
  /// In zh, this message translates to:
  /// **'跳转到集数'**
  String get jumpToEpisode;

  /// No description provided for @episodeCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 集'**
  String episodeCount(int count);

  /// No description provided for @moreFromSeason.
  ///
  /// In zh, this message translates to:
  /// **'本季其他剧集'**
  String get moreFromSeason;

  /// No description provided for @episodeNumber.
  ///
  /// In zh, this message translates to:
  /// **'集数'**
  String get episodeNumber;

  /// No description provided for @jump.
  ///
  /// In zh, this message translates to:
  /// **'跳转'**
  String get jump;

  /// No description provided for @showPrivateServers.
  ///
  /// In zh, this message translates to:
  /// **'显示私密服务器'**
  String get showPrivateServers;

  /// No description provided for @libraryStats.
  ///
  /// In zh, this message translates to:
  /// **'媒体库统计'**
  String get libraryStats;

  /// No description provided for @libraryStatsFailed.
  ///
  /// In zh, this message translates to:
  /// **'部分统计获取失败，请刷新重试。'**
  String get libraryStatsFailed;

  /// No description provided for @statsRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get statsRefresh;

  /// No description provided for @statsSingleVersion.
  ///
  /// In zh, this message translates to:
  /// **'不含多个版本'**
  String get statsSingleVersion;

  /// No description provided for @statsMultiVersion.
  ///
  /// In zh, this message translates to:
  /// **'含多个版本'**
  String get statsMultiVersion;

  /// No description provided for @serverCertificateWarning.
  ///
  /// In zh, this message translates to:
  /// **'仅此 HTTPS 线路将跳过证书验证。其他人可能冒充服务器并截获登录信息。'**
  String get serverCertificateWarning;

  /// No description provided for @serverUsernameRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入用户名。'**
  String get serverUsernameRequired;

  /// No description provided for @serverTestError.
  ///
  /// In zh, this message translates to:
  /// **'登录测试失败，请检查服务器地址和账号。'**
  String get serverTestError;

  /// No description provided for @fieldRequired.
  ///
  /// In zh, this message translates to:
  /// **'，必填'**
  String get fieldRequired;

  /// No description provided for @serverUseHttps.
  ///
  /// In zh, this message translates to:
  /// **'使用 HTTPS'**
  String get serverUseHttps;

  /// No description provided for @serverIgnoreCert.
  ///
  /// In zh, this message translates to:
  /// **'忽略此线路的证书错误'**
  String get serverIgnoreCert;

  /// No description provided for @serverKeepLogin.
  ///
  /// In zh, this message translates to:
  /// **'留空保留当前登录'**
  String get serverKeepLogin;

  /// No description provided for @serverBlankPassword.
  ///
  /// In zh, this message translates to:
  /// **'无密码账号可留空'**
  String get serverBlankPassword;

  /// No description provided for @serverVerifyRoute.
  ///
  /// In zh, this message translates to:
  /// **'请验证一次当前账号。密码会加密保存在本机，后续新增线路无需重填。'**
  String get serverVerifyRoute;

  /// No description provided for @serverConnectionStep.
  ///
  /// In zh, this message translates to:
  /// **'连接信息'**
  String get serverConnectionStep;

  /// No description provided for @serverDetailsStep.
  ///
  /// In zh, this message translates to:
  /// **'详细配置'**
  String get serverDetailsStep;

  /// No description provided for @serverSaveConnection.
  ///
  /// In zh, this message translates to:
  /// **'保存连接信息'**
  String get serverSaveConnection;

  /// No description provided for @serverSaveConfig.
  ///
  /// In zh, this message translates to:
  /// **'保存配置'**
  String get serverSaveConfig;

  /// No description provided for @serverPreviousStep.
  ///
  /// In zh, this message translates to:
  /// **'返回上页'**
  String get serverPreviousStep;

  /// No description provided for @serverSkipCheck.
  ///
  /// In zh, this message translates to:
  /// **'仍前往配置网络与备注'**
  String get serverSkipCheck;

  /// No description provided for @serverSettings.
  ///
  /// In zh, this message translates to:
  /// **'服务器设置'**
  String get serverSettings;

  /// No description provided for @serverServices.
  ///
  /// In zh, this message translates to:
  /// **'配套设施'**
  String get serverServices;

  /// No description provided for @serverNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络设置'**
  String get serverNetwork;

  /// No description provided for @serverNote.
  ///
  /// In zh, this message translates to:
  /// **'备注'**
  String get serverNote;

  /// No description provided for @serverPrivate.
  ///
  /// In zh, this message translates to:
  /// **'私密服务器'**
  String get serverPrivate;

  /// No description provided for @serverTest.
  ///
  /// In zh, this message translates to:
  /// **'测试'**
  String get serverTest;

  /// No description provided for @serverTestOk.
  ///
  /// In zh, this message translates to:
  /// **'测试成功'**
  String get serverTestOk;

  /// No description provided for @serverTestFailed.
  ///
  /// In zh, this message translates to:
  /// **'测试失败'**
  String get serverTestFailed;

  /// No description provided for @add.
  ///
  /// In zh, this message translates to:
  /// **'添加'**
  String get add;

  /// No description provided for @editServerNote.
  ///
  /// In zh, this message translates to:
  /// **'修改备注'**
  String get editServerNote;

  /// No description provided for @passwordRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入当前密码和新密码。'**
  String get passwordRequired;

  /// No description provided for @passwordMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入的新密码不一致。'**
  String get passwordMismatch;

  /// No description provided for @passwordIncorrect.
  ///
  /// In zh, this message translates to:
  /// **'当前密码错误或登录已失效，请核对后重试。'**
  String get passwordIncorrect;

  /// No description provided for @passwordRejected.
  ///
  /// In zh, this message translates to:
  /// **'服务器拒绝修改，请检查当前密码和新密码要求。'**
  String get passwordRejected;

  /// No description provided for @passwordUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'此服务器不支持在线修改密码。'**
  String get passwordUnavailable;

  /// No description provided for @passwordChangeFailed.
  ///
  /// In zh, this message translates to:
  /// **'密码修改失败。请检查连接后再试。'**
  String get passwordChangeFailed;

  /// No description provided for @changePassword.
  ///
  /// In zh, this message translates to:
  /// **'修改密码'**
  String get changePassword;

  /// No description provided for @passwordChanged.
  ///
  /// In zh, this message translates to:
  /// **'服务器密码已修改。'**
  String get passwordChanged;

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

  /// No description provided for @repeatPassword.
  ///
  /// In zh, this message translates to:
  /// **'确认新密码'**
  String get repeatPassword;

  /// No description provided for @serverRemovalIncomplete.
  ///
  /// In zh, this message translates to:
  /// **'未能完整移除账号'**
  String get serverRemovalIncomplete;

  /// No description provided for @noVisibleServers.
  ///
  /// In zh, this message translates to:
  /// **'暂无可见服务器'**
  String get noVisibleServers;

  /// No description provided for @manualSort.
  ///
  /// In zh, this message translates to:
  /// **'手动排序'**
  String get manualSort;

  /// No description provided for @lastWatched.
  ///
  /// In zh, this message translates to:
  /// **'上次观看'**
  String get lastWatched;

  /// No description provided for @hideWatchedDate.
  ///
  /// In zh, this message translates to:
  /// **'隐藏上次观看日期'**
  String get hideWatchedDate;

  /// No description provided for @makePrivate.
  ///
  /// In zh, this message translates to:
  /// **'设为私密'**
  String get makePrivate;

  /// No description provided for @watchHistory.
  ///
  /// In zh, this message translates to:
  /// **'观看历史'**
  String get watchHistory;

  /// No description provided for @playStrmDirect.
  ///
  /// In zh, this message translates to:
  /// **'STRM 直链播放'**
  String get playStrmDirect;

  /// No description provided for @disablePreload.
  ///
  /// In zh, this message translates to:
  /// **'禁用图片预加载'**
  String get disablePreload;

  /// No description provided for @watchedToday.
  ///
  /// In zh, this message translates to:
  /// **'今天看过'**
  String get watchedToday;

  /// No description provided for @watchedYesterday.
  ///
  /// In zh, this message translates to:
  /// **'昨天看过'**
  String get watchedYesterday;

  /// No description provided for @watchedDaysAgo.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天前看过'**
  String watchedDaysAgo(int days);

  /// No description provided for @historyCurrent.
  ///
  /// In zh, this message translates to:
  /// **'没有更新的记录'**
  String get historyCurrent;

  /// No description provided for @historyUpdated.
  ///
  /// In zh, this message translates to:
  /// **'已更新 {count} 条记录'**
  String historyUpdated(int count);

  /// No description provided for @historySyncFailed.
  ///
  /// In zh, this message translates to:
  /// **'同步失败，已保留本机记录'**
  String get historySyncFailed;

  /// No description provided for @historyClearConfirm.
  ///
  /// In zh, this message translates to:
  /// **'清空此账号的本机观看历史？'**
  String get historyClearConfirm;

  /// No description provided for @historyDeleteConfirm.
  ///
  /// In zh, this message translates to:
  /// **'删除这条本机记录？'**
  String get historyDeleteConfirm;

  /// No description provided for @historyDeleteHint.
  ///
  /// In zh, this message translates to:
  /// **'只删除本机记录。下次手动同步时，Emby 上的记录会重新导入。'**
  String get historyDeleteHint;

  /// No description provided for @clear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get clear;

  /// No description provided for @delete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get delete;

  /// No description provided for @historyDeleteFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除失败，请重试'**
  String get historyDeleteFailed;

  /// No description provided for @historyEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无本机观看记录'**
  String get historyEmpty;

  /// No description provided for @historyClear.
  ///
  /// In zh, this message translates to:
  /// **'清空本机观看历史'**
  String get historyClear;

  /// No description provided for @historySync.
  ///
  /// In zh, this message translates to:
  /// **'同步'**
  String get historySync;

  /// No description provided for @historyDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除本机记录'**
  String get historyDelete;

  /// No description provided for @netManageCore.
  ///
  /// In zh, this message translates to:
  /// **'网络服务'**
  String get netManageCore;

  /// No description provided for @netStopped.
  ///
  /// In zh, this message translates to:
  /// **'未运行'**
  String get netStopped;

  /// No description provided for @netRunningSince.
  ///
  /// In zh, this message translates to:
  /// **'运行中 · 启动时间'**
  String get netRunningSince;

  /// No description provided for @netRestart.
  ///
  /// In zh, this message translates to:
  /// **'重启网络服务'**
  String get netRestart;

  /// No description provided for @netConfiguration.
  ///
  /// In zh, this message translates to:
  /// **'网络配置'**
  String get netConfiguration;

  /// No description provided for @netIpv6Hint.
  ///
  /// In zh, this message translates to:
  /// **'允许播放器连接 IPv6 地址。'**
  String get netIpv6Hint;

  /// No description provided for @netDns.
  ///
  /// In zh, this message translates to:
  /// **'使用系统 DNS'**
  String get netDns;

  /// No description provided for @netDnsHint.
  ///
  /// In zh, this message translates to:
  /// **'使用 Windows 的设置查找网站地址。'**
  String get netDnsHint;

  /// No description provided for @netRestartHint.
  ///
  /// In zh, this message translates to:
  /// **'更改这些设置会重新连接网络。'**
  String get netRestartHint;

  /// No description provided for @netLatencyTests.
  ///
  /// In zh, this message translates to:
  /// **'延迟测试'**
  String get netLatencyTests;

  /// No description provided for @netTestOptions.
  ///
  /// In zh, this message translates to:
  /// **'测试地址与超时'**
  String get netTestOptions;

  /// No description provided for @netTestSettings.
  ///
  /// In zh, this message translates to:
  /// **'测速设置'**
  String get netTestSettings;

  /// No description provided for @netConcurrent.
  ///
  /// In zh, this message translates to:
  /// **'同时测速的节点数'**
  String get netConcurrent;

  /// No description provided for @netLogging.
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get netLogging;

  /// No description provided for @netLogLevel.
  ///
  /// In zh, this message translates to:
  /// **'记录哪些日志'**
  String get netLogLevel;

  /// No description provided for @netLogLimit.
  ///
  /// In zh, this message translates to:
  /// **'保留条数'**
  String get netLogLimit;

  /// No description provided for @netLogRetention.
  ///
  /// In zh, this message translates to:
  /// **'退出播放器或重启网络服务后，日志会自动清空。'**
  String get netLogRetention;

  /// No description provided for @netGeoData.
  ///
  /// In zh, this message translates to:
  /// **'地理数据'**
  String get netGeoData;

  /// No description provided for @netGeoBundled.
  ///
  /// In zh, this message translates to:
  /// **'使用内置数据'**
  String get netGeoBundled;

  /// No description provided for @netUpdated.
  ///
  /// In zh, this message translates to:
  /// **'上次更新'**
  String get netUpdated;

  /// No description provided for @netUpdateNow.
  ///
  /// In zh, this message translates to:
  /// **'立即更新'**
  String get netUpdateNow;

  /// No description provided for @netGeoHint.
  ///
  /// In zh, this message translates to:
  /// **'规则模式可直接使用内置数据。点击更新可从 MetaCubeX 下载新版，完成后会重新连接。'**
  String get netGeoHint;

  /// No description provided for @netResetTitle.
  ///
  /// In zh, this message translates to:
  /// **'重置失效的分组选择？'**
  String get netResetTitle;

  /// No description provided for @netResetHint.
  ///
  /// In zh, this message translates to:
  /// **'以下分组中原来选择的节点已失效。更新后会重新选择节点，连接线路可能会改变。'**
  String get netResetHint;

  /// No description provided for @netResetUpdate.
  ///
  /// In zh, this message translates to:
  /// **'重置并更新'**
  String get netResetUpdate;

  /// No description provided for @netLocalProfile.
  ///
  /// In zh, this message translates to:
  /// **'本地配置'**
  String get netLocalProfile;

  /// No description provided for @netFeed.
  ///
  /// In zh, this message translates to:
  /// **'订阅'**
  String get netFeed;

  /// No description provided for @netFeedSummary.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个节点 · {rules} 条规则'**
  String netFeedSummary(int count, int rules);

  /// No description provided for @listSeparator.
  ///
  /// In zh, this message translates to:
  /// **'、'**
  String get listSeparator;

  /// No description provided for @netFeedInUse.
  ///
  /// In zh, this message translates to:
  /// **'{uses} 正在使用此订阅，请先切换出口。'**
  String netFeedInUse(Object uses);

  /// No description provided for @netImport.
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get netImport;

  /// No description provided for @netImportFile.
  ///
  /// In zh, this message translates to:
  /// **'从本地文件导入'**
  String get netImportFile;

  /// No description provided for @netRefreshAll.
  ///
  /// In zh, this message translates to:
  /// **'全部更新'**
  String get netRefreshAll;

  /// No description provided for @netDefaultInterval.
  ///
  /// In zh, this message translates to:
  /// **'默认更新间隔'**
  String get netDefaultInterval;

  /// No description provided for @netLocal.
  ///
  /// In zh, this message translates to:
  /// **'本地'**
  String get netLocal;

  /// No description provided for @netNodeCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个节点'**
  String netNodeCount(int count);

  /// No description provided for @netNodesOnly.
  ///
  /// In zh, this message translates to:
  /// **'仅节点'**
  String get netNodesOnly;

  /// No description provided for @netSkipped.
  ///
  /// In zh, this message translates to:
  /// **'跳过 {count} 个'**
  String netSkipped(int count);

  /// No description provided for @netDragHint.
  ///
  /// In zh, this message translates to:
  /// **'拖动排序，或按 Alt + ↑ / ↓'**
  String get netDragHint;

  /// No description provided for @netImportedAt.
  ///
  /// In zh, this message translates to:
  /// **'导入于'**
  String get netImportedAt;

  /// No description provided for @netUpdatedAt.
  ///
  /// In zh, this message translates to:
  /// **'更新于'**
  String get netUpdatedAt;

  /// No description provided for @netAutoRefresh.
  ///
  /// In zh, this message translates to:
  /// **'自动更新'**
  String get netAutoRefresh;

  /// No description provided for @netManageNodes.
  ///
  /// In zh, this message translates to:
  /// **'管理节点'**
  String get netManageNodes;

  /// No description provided for @netExpired.
  ///
  /// In zh, this message translates to:
  /// **'已到期'**
  String get netExpired;

  /// No description provided for @netExpires.
  ///
  /// In zh, this message translates to:
  /// **'到期'**
  String get netExpires;

  /// No description provided for @netImportLocal.
  ///
  /// In zh, this message translates to:
  /// **'导入本地配置'**
  String get netImportLocal;

  /// No description provided for @netImportHint.
  ///
  /// In zh, this message translates to:
  /// **'仅导入文件内容，不保存文件路径或自动更新。'**
  String get netImportHint;

  /// No description provided for @netTraffic.
  ///
  /// In zh, this message translates to:
  /// **'网络流量'**
  String get netTraffic;

  /// No description provided for @netTrafficError.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法读取流量'**
  String get netTrafficError;

  /// No description provided for @netDownloaded.
  ///
  /// In zh, this message translates to:
  /// **'累计下载'**
  String get netDownloaded;

  /// No description provided for @netUploaded.
  ///
  /// In zh, this message translates to:
  /// **'累计上传'**
  String get netUploaded;

  /// No description provided for @netMemory.
  ///
  /// In zh, this message translates to:
  /// **'代理占用的内存'**
  String get netMemory;

  /// No description provided for @netDisconnectTitle.
  ///
  /// In zh, this message translates to:
  /// **'断开全部连接？'**
  String get netDisconnectTitle;

  /// No description provided for @netDisconnectWarning.
  ///
  /// In zh, this message translates to:
  /// **'这会中断正在播放的视频和其他网络请求。'**
  String get netDisconnectWarning;

  /// No description provided for @netDisconnectConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认断开'**
  String get netDisconnectConfirm;

  /// No description provided for @netAllServices.
  ///
  /// In zh, this message translates to:
  /// **'全部服务'**
  String get netAllServices;

  /// No description provided for @netThirdParty.
  ///
  /// In zh, this message translates to:
  /// **'第三方服务'**
  String get netThirdParty;

  /// No description provided for @netActiveConnections.
  ///
  /// In zh, this message translates to:
  /// **'活动连接'**
  String get netActiveConnections;

  /// No description provided for @netSearchConnections.
  ///
  /// In zh, this message translates to:
  /// **'搜索网站、规则或线路'**
  String get netSearchConnections;

  /// No description provided for @netDisconnectAll.
  ///
  /// In zh, this message translates to:
  /// **'断开全部连接'**
  String get netDisconnectAll;

  /// No description provided for @netDisconnectError.
  ///
  /// In zh, this message translates to:
  /// **'部分连接未能断开，请重试。'**
  String get netDisconnectError;

  /// No description provided for @netConnectionsError.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法读取连接'**
  String get netConnectionsError;

  /// No description provided for @netConnectionsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有符合条件的连接'**
  String get netConnectionsEmpty;

  /// No description provided for @netDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开连接'**
  String get netDisconnect;

  /// No description provided for @netExported.
  ///
  /// In zh, this message translates to:
  /// **'已导出'**
  String get netExported;

  /// No description provided for @netActionFailed.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请重试。'**
  String get netActionFailed;

  /// No description provided for @netLiveLogs.
  ///
  /// In zh, this message translates to:
  /// **'实时日志'**
  String get netLiveLogs;

  /// No description provided for @netSearchLogs.
  ///
  /// In zh, this message translates to:
  /// **'搜索日志'**
  String get netSearchLogs;

  /// No description provided for @netAllLevels.
  ///
  /// In zh, this message translates to:
  /// **'全部级别'**
  String get netAllLevels;

  /// No description provided for @netResume.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get netResume;

  /// No description provided for @netNewest.
  ///
  /// In zh, this message translates to:
  /// **'最新在前'**
  String get netNewest;

  /// No description provided for @netOldest.
  ///
  /// In zh, this message translates to:
  /// **'最早在前'**
  String get netOldest;

  /// No description provided for @netExport.
  ///
  /// In zh, this message translates to:
  /// **'导出'**
  String get netExport;

  /// No description provided for @netLogHint.
  ///
  /// In zh, this message translates to:
  /// **'只在此页打开时记录日志。复制或导出的结果可能包含域名和 IP 地址。'**
  String get netLogHint;

  /// No description provided for @netLogsDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已在高级设置中关闭日志'**
  String get netLogsDisabled;

  /// No description provided for @netLogsOffline.
  ///
  /// In zh, this message translates to:
  /// **'日志连接已断开'**
  String get netLogsOffline;

  /// No description provided for @netLogsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂无匹配的日志'**
  String get netLogsEmpty;

  /// No description provided for @netCoreTimeout.
  ///
  /// In zh, this message translates to:
  /// **'网络连接准备时间过长。请重试或更改连接方式。'**
  String get netCoreTimeout;

  /// No description provided for @netGeoRequired.
  ///
  /// In zh, this message translates to:
  /// **'无法加载地理数据。请在「高级」中更新，或重新安装播放器。'**
  String get netGeoRequired;

  /// No description provided for @netRuleRejected.
  ///
  /// In zh, this message translates to:
  /// **'当前规则拒绝访问测速地址。请更换测速地址或调整规则后重试。'**
  String get netRuleRejected;

  /// No description provided for @netRuleProbe.
  ///
  /// In zh, this message translates to:
  /// **'按当前规则无法打开测速地址，请检查连接方式或更换测速地址。'**
  String get netRuleProbe;

  /// No description provided for @netStaleSelection.
  ///
  /// In zh, this message translates to:
  /// **'正在使用的策略组选择已失效。请在「订阅」中手动更新并确认重置。'**
  String get netStaleSelection;

  /// No description provided for @netManualSelect.
  ///
  /// In zh, this message translates to:
  /// **'手动选择'**
  String get netManualSelect;

  /// No description provided for @netAutoTest.
  ///
  /// In zh, this message translates to:
  /// **'自动测速'**
  String get netAutoTest;

  /// No description provided for @netFallback.
  ///
  /// In zh, this message translates to:
  /// **'故障转移'**
  String get netFallback;

  /// No description provided for @netBalance.
  ///
  /// In zh, this message translates to:
  /// **'负载均衡'**
  String get netBalance;

  /// No description provided for @netRulesEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已启用 {rules} 条订阅规则'**
  String netRulesEnabled(int rules);

  /// No description provided for @netGlobalProxy.
  ///
  /// In zh, this message translates to:
  /// **'全局出口 · {selected}'**
  String netGlobalProxy(Object selected);

  /// No description provided for @netRule.
  ///
  /// In zh, this message translates to:
  /// **'规则'**
  String get netRule;

  /// No description provided for @netGlobal.
  ///
  /// In zh, this message translates to:
  /// **'全局'**
  String get netGlobal;

  /// No description provided for @netGlobalOnly.
  ///
  /// In zh, this message translates to:
  /// **'当前订阅没有可用的规则，仅支持全局模式。'**
  String get netGlobalOnly;

  /// No description provided for @netSearchNodes.
  ///
  /// In zh, this message translates to:
  /// **'搜索分组或节点'**
  String get netSearchNodes;

  /// No description provided for @clearSearch.
  ///
  /// In zh, this message translates to:
  /// **'清除搜索'**
  String get clearSearch;

  /// No description provided for @netFeedOrder.
  ///
  /// In zh, this message translates to:
  /// **'订阅顺序'**
  String get netFeedOrder;

  /// No description provided for @netSortName.
  ///
  /// In zh, this message translates to:
  /// **'按名称排序'**
  String get netSortName;

  /// No description provided for @netSortLatency.
  ///
  /// In zh, this message translates to:
  /// **'按延迟排序'**
  String get netSortLatency;

  /// No description provided for @netTestAll.
  ///
  /// In zh, this message translates to:
  /// **'全部测速'**
  String get netTestAll;

  /// No description provided for @netExpandAll.
  ///
  /// In zh, this message translates to:
  /// **'全部展开'**
  String get netExpandAll;

  /// No description provided for @netCollapseAll.
  ///
  /// In zh, this message translates to:
  /// **'全部收起'**
  String get netCollapseAll;

  /// No description provided for @netTesting.
  ///
  /// In zh, this message translates to:
  /// **'正在测速，还剩 {remaining} 个'**
  String netTesting(int remaining);

  /// No description provided for @netCurrentGlobal.
  ///
  /// In zh, this message translates to:
  /// **'当前全局出口'**
  String get netCurrentGlobal;

  /// No description provided for @netSetGlobal.
  ///
  /// In zh, this message translates to:
  /// **'设为全局出口'**
  String get netSetGlobal;

  /// No description provided for @netTestGroup.
  ///
  /// In zh, this message translates to:
  /// **'分组测速 · {title}'**
  String netTestGroup(Object title);

  /// No description provided for @netShowMore.
  ///
  /// In zh, this message translates to:
  /// **'显示更多（剩余 {remaining} 个）'**
  String netShowMore(int remaining);

  /// No description provided for @netUdpHint.
  ///
  /// In zh, this message translates to:
  /// **'订阅声明支持 UDP'**
  String get netUdpHint;

  /// No description provided for @netTestFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get netTestFailed;

  /// No description provided for @netTestUrl.
  ///
  /// In zh, this message translates to:
  /// **'测试地址（HTTPS）'**
  String get netTestUrl;

  /// No description provided for @netTestTimeout.
  ///
  /// In zh, this message translates to:
  /// **'超时（1000–30000 毫秒）'**
  String get netTestTimeout;

  /// No description provided for @netRulesUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'订阅包含不支持的策略，仅导入了节点。'**
  String get netRulesUnsupported;

  /// No description provided for @netNoRules.
  ///
  /// In zh, this message translates to:
  /// **'此订阅不含可用规则。'**
  String get netNoRules;

  /// No description provided for @netRulesOff.
  ///
  /// In zh, this message translates to:
  /// **'已停用 · 当前为全局模式'**
  String get netRulesOff;

  /// No description provided for @netRulesUnused.
  ///
  /// In zh, this message translates to:
  /// **'已选择规则模式，当前没有服务使用内置代理。'**
  String get netRulesUnused;

  /// No description provided for @netRulesActive.
  ///
  /// In zh, this message translates to:
  /// **'已启用 · 仅分流使用内置代理的请求'**
  String get netRulesActive;

  /// No description provided for @netRulesHint.
  ///
  /// In zh, this message translates to:
  /// **'默认出口和应用分流可在概览中修改。'**
  String get netRulesHint;

  /// No description provided for @netGoOverview.
  ///
  /// In zh, this message translates to:
  /// **'前往概览'**
  String get netGoOverview;

  /// No description provided for @netFeedRules.
  ///
  /// In zh, this message translates to:
  /// **'订阅规则'**
  String get netFeedRules;

  /// No description provided for @netRulesSummary.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条规则 · {sets} 个规则集'**
  String netRulesSummary(int count, int sets);

  /// No description provided for @netProxyMode.
  ///
  /// In zh, this message translates to:
  /// **'代理模式'**
  String get netProxyMode;

  /// No description provided for @netMatchHint.
  ///
  /// In zh, this message translates to:
  /// **'按订阅顺序匹配，首条命中的规则生效。未命中时使用全局出口 {selected}。'**
  String netMatchHint(Object selected);

  /// No description provided for @previousPage.
  ///
  /// In zh, this message translates to:
  /// **'上一页'**
  String get previousPage;

  /// No description provided for @nextPage.
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get nextPage;

  /// No description provided for @netSearchRules.
  ///
  /// In zh, this message translates to:
  /// **'搜索类型、内容或目标'**
  String get netSearchRules;

  /// No description provided for @netRulesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'未找到匹配的规则。'**
  String get netRulesEmpty;

  /// No description provided for @netAllRequests.
  ///
  /// In zh, this message translates to:
  /// **'全部请求'**
  String get netAllRequests;

  /// No description provided for @netCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'检测失败'**
  String get netCheckFailed;

  /// No description provided for @netByRules.
  ///
  /// In zh, this message translates to:
  /// **'按订阅规则分流'**
  String get netByRules;

  /// No description provided for @netActiveFeed.
  ///
  /// In zh, this message translates to:
  /// **'当前订阅'**
  String get netActiveFeed;

  /// No description provided for @netNoQuota.
  ///
  /// In zh, this message translates to:
  /// **'未提供套餐流量'**
  String get netNoQuota;

  /// No description provided for @netRuleMode.
  ///
  /// In zh, this message translates to:
  /// **'按规则分流'**
  String get netRuleMode;

  /// No description provided for @netNodeOrGroup.
  ///
  /// In zh, this message translates to:
  /// **'全局节点或策略组'**
  String get netNodeOrGroup;

  /// No description provided for @netSwitchProxy.
  ///
  /// In zh, this message translates to:
  /// **'切换代理'**
  String get netSwitchProxy;

  /// No description provided for @netChecks.
  ///
  /// In zh, this message translates to:
  /// **'网络检测'**
  String get netChecks;

  /// No description provided for @netChecksHint.
  ///
  /// In zh, this message translates to:
  /// **'检测使用第三方服务的网络出口。查询 IP 会访问 api.ipify.org。'**
  String get netChecksHint;

  /// No description provided for @netServiceOffline.
  ///
  /// In zh, this message translates to:
  /// **'网络服务已停止。重新启动后即可更改连接设置。'**
  String get netServiceOffline;

  /// No description provided for @netRetryService.
  ///
  /// In zh, this message translates to:
  /// **'重试启动网络服务'**
  String get netRetryService;

  /// No description provided for @netCore.
  ///
  /// In zh, this message translates to:
  /// **'网络服务'**
  String get netCore;

  /// No description provided for @netStarted.
  ///
  /// In zh, this message translates to:
  /// **'启动时间'**
  String get netStarted;

  /// No description provided for @netOverview.
  ///
  /// In zh, this message translates to:
  /// **'概览'**
  String get netOverview;

  /// No description provided for @netProxies.
  ///
  /// In zh, this message translates to:
  /// **'代理'**
  String get netProxies;

  /// No description provided for @netSubscriptions.
  ///
  /// In zh, this message translates to:
  /// **'订阅'**
  String get netSubscriptions;

  /// No description provided for @netConnections.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get netConnections;

  /// No description provided for @netRules.
  ///
  /// In zh, this message translates to:
  /// **'规则'**
  String get netRules;

  /// No description provided for @netAdvanced.
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get netAdvanced;

  /// No description provided for @netWindowsWarning.
  ///
  /// In zh, this message translates to:
  /// **'无法使用 Windows 代理设置。只有使用系统代理的连接会受影响。'**
  String get netWindowsWarning;

  /// No description provided for @netGeoRecovery.
  ///
  /// In zh, this message translates to:
  /// **'地理数据缺失或损坏。点击「更改连接方式」，再点击「确认并连接」，可暂时停用订阅规则并保留节点。'**
  String get netGeoRecovery;

  /// No description provided for @netDisableRules.
  ///
  /// In zh, this message translates to:
  /// **'地理数据缺失或损坏。确认后将暂时停用订阅规则，保留订阅与已选节点。'**
  String get netDisableRules;

  /// No description provided for @netDeactivateHint.
  ///
  /// In zh, this message translates to:
  /// **'停用当前订阅并保留列表。单独使用内置代理的服务器将在重新激活前暂停连接。'**
  String get netDeactivateHint;

  /// No description provided for @startupReading.
  ///
  /// In zh, this message translates to:
  /// **'正在读取本地数据…'**
  String get startupReading;

  /// No description provided for @startupFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法读取本地数据或登录信息。请检查磁盘空间和访问权限后重试。'**
  String get startupFailed;

  /// No description provided for @roomRequest.
  ///
  /// In zh, this message translates to:
  /// **'收到播放请求'**
  String get roomRequest;

  /// No description provided for @roomReconnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在重连'**
  String get roomReconnecting;

  /// No description provided for @roomSyncProblem.
  ///
  /// In zh, this message translates to:
  /// **'同步遇到问题，点此查看'**
  String get roomSyncProblem;

  /// No description provided for @roomSent.
  ///
  /// In zh, this message translates to:
  /// **'请求已发送'**
  String get roomSent;

  /// No description provided for @roomWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待缓冲'**
  String get roomWaiting;

  /// No description provided for @roomLabel.
  ///
  /// In zh, this message translates to:
  /// **'房间'**
  String get roomLabel;

  /// No description provided for @netGroupSummary.
  ///
  /// In zh, this message translates to:
  /// **'{nodes} 个节点 · {groups} 个分组'**
  String netGroupSummary(int nodes, int groups);

  /// No description provided for @netRuleCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条规则'**
  String netRuleCount(int count);

  /// No description provided for @roomLoginComplete.
  ///
  /// In zh, this message translates to:
  /// **'请返回 Seal Player 查看登录结果。'**
  String get roomLoginComplete;

  /// No description provided for @roomLoginInvalid.
  ///
  /// In zh, this message translates to:
  /// **'登录链接无效，请回到 Seal Player 重新登录。'**
  String get roomLoginInvalid;

  /// No description provided for @roomSignInToJoin.
  ///
  /// In zh, this message translates to:
  /// **'可以先粘贴邀请链接，登录后再加入房间。'**
  String get roomSignInToJoin;

  /// No description provided for @roomIgnore.
  ///
  /// In zh, this message translates to:
  /// **'忽略'**
  String get roomIgnore;

  /// No description provided for @roomCopyFailed.
  ///
  /// In zh, this message translates to:
  /// **'复制失败，请选中房间码手动复制。'**
  String get roomCopyFailed;

  /// No description provided for @playerPosition.
  ///
  /// In zh, this message translates to:
  /// **'播放进度'**
  String get playerPosition;

  /// No description provided for @roomMainConnection.
  ///
  /// In zh, this message translates to:
  /// **'实时同步'**
  String get roomMainConnection;

  /// No description provided for @roomBackupConnection.
  ///
  /// In zh, this message translates to:
  /// **'定时同步'**
  String get roomBackupConnection;

  /// No description provided for @netDebug.
  ///
  /// In zh, this message translates to:
  /// **'调试'**
  String get netDebug;

  /// No description provided for @netInfo.
  ///
  /// In zh, this message translates to:
  /// **'信息'**
  String get netInfo;

  /// No description provided for @netWarning.
  ///
  /// In zh, this message translates to:
  /// **'警告'**
  String get netWarning;

  /// No description provided for @netLogError.
  ///
  /// In zh, this message translates to:
  /// **'错误'**
  String get netLogError;

  /// No description provided for @detailYes.
  ///
  /// In zh, this message translates to:
  /// **'是'**
  String get detailYes;

  /// No description provided for @detailNo.
  ///
  /// In zh, this message translates to:
  /// **'否'**
  String get detailNo;

  /// No description provided for @episodeInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的集数。'**
  String get episodeInvalid;

  /// No description provided for @unwatchedCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项未看'**
  String unwatchedCount(int count);

  /// No description provided for @roomJoinTab.
  ///
  /// In zh, this message translates to:
  /// **'加入房间'**
  String get roomJoinTab;

  /// No description provided for @roomCreateTab.
  ///
  /// In zh, this message translates to:
  /// **'创建房间'**
  String get roomCreateTab;

  /// No description provided for @roomEmptyChoice.
  ///
  /// In zh, this message translates to:
  /// **'仅建空房间，稍后选片'**
  String get roomEmptyChoice;

  /// No description provided for @roomCreateEmpty.
  ///
  /// In zh, this message translates to:
  /// **'创建房间'**
  String get roomCreateEmpty;

  /// No description provided for @roomSignedIn.
  ///
  /// In zh, this message translates to:
  /// **'已登录'**
  String get roomSignedIn;

  /// No description provided for @roomSignedOut.
  ///
  /// In zh, this message translates to:
  /// **'未登录'**
  String get roomSignedOut;

  /// No description provided for @roomAuthorizing.
  ///
  /// In zh, this message translates to:
  /// **'请在浏览器中完成登录…'**
  String get roomAuthorizing;

  /// No description provided for @roomConnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在连接房间…'**
  String get roomConnecting;

  /// No description provided for @roomEntryPolicy.
  ///
  /// In zh, this message translates to:
  /// **'入房方式'**
  String get roomEntryPolicy;

  /// No description provided for @roomEntryCode.
  ///
  /// In zh, this message translates to:
  /// **'凭房间码加入'**
  String get roomEntryCode;

  /// No description provided for @roomEntryPassword.
  ///
  /// In zh, this message translates to:
  /// **'凭房间码和密码加入'**
  String get roomEntryPassword;

  /// No description provided for @roomEntryApproval.
  ///
  /// In zh, this message translates to:
  /// **'申请通过后加入'**
  String get roomEntryApproval;

  /// No description provided for @roomEntryInvite.
  ///
  /// In zh, this message translates to:
  /// **'仅限一次性邀请'**
  String get roomEntryInvite;

  /// No description provided for @roomEntryWarning.
  ///
  /// In zh, this message translates to:
  /// **'改为「{method}」后，之前的申请和邀请都会失效。'**
  String roomEntryWarning(String method);

  /// No description provided for @roomEntrySave.
  ///
  /// In zh, this message translates to:
  /// **'确认更改'**
  String get roomEntrySave;

  /// No description provided for @roomLocked.
  ///
  /// In zh, this message translates to:
  /// **'房间已锁定'**
  String get roomLocked;

  /// No description provided for @roomUnlocked.
  ///
  /// In zh, this message translates to:
  /// **'房间已解锁'**
  String get roomUnlocked;

  /// No description provided for @roomAdminLocked.
  ///
  /// In zh, this message translates to:
  /// **'网站管理员已锁定房间，暂时无法接纳新成员。'**
  String get roomAdminLocked;

  /// No description provided for @roomRequests.
  ///
  /// In zh, this message translates to:
  /// **'入房申请'**
  String get roomRequests;

  /// No description provided for @roomRequestsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'暂时没有人申请加入。'**
  String get roomRequestsEmpty;

  /// No description provided for @roomRequestNumber.
  ///
  /// In zh, this message translates to:
  /// **'{device} · 申请号 {number}'**
  String roomRequestNumber(String device, String number);

  /// No description provided for @roomApprove.
  ///
  /// In zh, this message translates to:
  /// **'同意'**
  String get roomApprove;

  /// No description provided for @roomReject.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get roomReject;

  /// No description provided for @roomRequestExpired.
  ///
  /// In zh, this message translates to:
  /// **'这条申请已过期或已处理。'**
  String get roomRequestExpired;

  /// No description provided for @roomCreateInvite.
  ///
  /// In zh, this message translates to:
  /// **'生成并复制一次性邀请链接'**
  String get roomCreateInvite;

  /// No description provided for @roomInviteExpiry.
  ///
  /// In zh, this message translates to:
  /// **'每条链接限用一次，10 分钟内有效。'**
  String get roomInviteExpiry;

  /// No description provided for @roomRefreshRequests.
  ///
  /// In zh, this message translates to:
  /// **'刷新入房申请'**
  String get roomRefreshRequests;

  /// No description provided for @roomCopyRetry.
  ///
  /// In zh, this message translates to:
  /// **'复制失败，请重试。'**
  String get roomCopyRetry;

  /// No description provided for @roomDeviceCount.
  ///
  /// In zh, this message translates to:
  /// **'房间设备 · {online}/{total} 在线'**
  String roomDeviceCount(int online, int total);

  /// No description provided for @roomRemoveMember.
  ///
  /// In zh, this message translates to:
  /// **'移出房间'**
  String get roomRemoveMember;

  /// No description provided for @roomRemovePrompt.
  ///
  /// In zh, this message translates to:
  /// **'将 {device} 所属的成员移出房间？该成员的所有设备都会断开。'**
  String roomRemovePrompt(String device);

  /// No description provided for @roomSettingsChanged.
  ///
  /// In zh, this message translates to:
  /// **'房间设置已更新，请核对后再试。'**
  String get roomSettingsChanged;

  /// No description provided for @roomPasswordRequired.
  ///
  /// In zh, this message translates to:
  /// **'请设置房间密码'**
  String get roomPasswordRequired;

  /// No description provided for @roomWaitingDecision.
  ///
  /// In zh, this message translates to:
  /// **'等待房主同意'**
  String get roomWaitingDecision;

  /// No description provided for @roomNotSynced.
  ///
  /// In zh, this message translates to:
  /// **'当前播放还没有与房间同步。'**
  String get roomNotSynced;

  /// No description provided for @netSwitchTitle.
  ///
  /// In zh, this message translates to:
  /// **'网络切换'**
  String get netSwitchTitle;

  /// No description provided for @netProxyShort.
  ///
  /// In zh, this message translates to:
  /// **'代理'**
  String get netProxyShort;

  /// No description provided for @netSystemShort.
  ///
  /// In zh, this message translates to:
  /// **'系统'**
  String get netSystemShort;

  /// No description provided for @netOpenFull.
  ///
  /// In zh, this message translates to:
  /// **'打开完整网络设置'**
  String get netOpenFull;

  /// No description provided for @netSwitching.
  ///
  /// In zh, this message translates to:
  /// **'正在切换并检查连接…'**
  String get netSwitching;

  /// No description provided for @netReadyVersion.
  ///
  /// In zh, this message translates to:
  /// **'网络服务 {version} 运行中'**
  String netReadyVersion(String version);

  /// No description provided for @netPing.
  ///
  /// In zh, this message translates to:
  /// **'延迟'**
  String get netPing;

  /// No description provided for @netMeasuring.
  ///
  /// In zh, this message translates to:
  /// **'测速中…'**
  String get netMeasuring;

  /// No description provided for @netTimedOut.
  ///
  /// In zh, this message translates to:
  /// **'超时'**
  String get netTimedOut;

  /// No description provided for @netRate.
  ///
  /// In zh, this message translates to:
  /// **'实时网速'**
  String get netRate;

  /// No description provided for @netServerSpecific.
  ///
  /// In zh, this message translates to:
  /// **'“{server}”单独使用{mode}，不跟随默认设置。'**
  String netServerSpecific(String server, String mode);

  /// No description provided for @netEmbySpecific.
  ///
  /// In zh, this message translates to:
  /// **'Emby 单独使用{mode}。'**
  String netEmbySpecific(String mode);

  /// No description provided for @netFollow.
  ///
  /// In zh, this message translates to:
  /// **'跟随默认'**
  String get netFollow;

  /// No description provided for @netGoFeeds.
  ///
  /// In zh, this message translates to:
  /// **'前往订阅管理'**
  String get netGoFeeds;

  /// No description provided for @netUseFeedNow.
  ///
  /// In zh, this message translates to:
  /// **'启用并切换到代理'**
  String get netUseFeedNow;

  /// No description provided for @netPlayerFeeds.
  ///
  /// In zh, this message translates to:
  /// **'请在设置的“网络”中添加订阅。'**
  String get netPlayerFeeds;

  /// No description provided for @netWindowsAddress.
  ///
  /// In zh, this message translates to:
  /// **'系统代理 · {address}'**
  String netWindowsAddress(String address);

  /// No description provided for @netBypassCount.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 条规则会绕过代理。'**
  String netBypassCount(int count);

  /// No description provided for @netLocalBypass.
  ///
  /// In zh, this message translates to:
  /// **'本地地址直连'**
  String get netLocalBypass;

  /// No description provided for @netWindowsHint.
  ///
  /// In zh, this message translates to:
  /// **'请使用固定的代理地址，并为 HTTP 和 HTTPS 设置相同的地址。这里无法使用自动检测和代理脚本。'**
  String get netWindowsHint;

  /// No description provided for @netRecheck.
  ///
  /// In zh, this message translates to:
  /// **'重新检测'**
  String get netRecheck;

  /// No description provided for @netWindowsSettings.
  ///
  /// In zh, this message translates to:
  /// **'打开 Windows 代理设置'**
  String get netWindowsSettings;

  /// No description provided for @netIpv6.
  ///
  /// In zh, this message translates to:
  /// **'允许 IPv6 连接'**
  String get netIpv6;

  /// No description provided for @netDelayMs.
  ///
  /// In zh, this message translates to:
  /// **'{delay} ms'**
  String netDelayMs(String delay);

  /// No description provided for @roomLive.
  ///
  /// In zh, this message translates to:
  /// **'一起看 · 房间 {code}'**
  String roomLive(String code);

  /// No description provided for @roomPasswordTooLong.
  ///
  /// In zh, this message translates to:
  /// **'密码太长，请换一个短一些的密码。'**
  String get roomPasswordTooLong;

  /// No description provided for @netUdpBadge.
  ///
  /// In zh, this message translates to:
  /// **'{protocol} · UDP'**
  String netUdpBadge(String protocol);

  /// No description provided for @netWindowsOff.
  ///
  /// In zh, this message translates to:
  /// **'系统代理已关闭'**
  String get netWindowsOff;

  /// No description provided for @netWindowsPending.
  ///
  /// In zh, this message translates to:
  /// **'Windows 代理设置有变化。播放结束后，播放器会自动更新连接。'**
  String get netWindowsPending;

  /// No description provided for @netWindowsUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法使用当前的 Windows 代理设置。'**
  String get netWindowsUnavailable;

  /// No description provided for @settingsStartup.
  ///
  /// In zh, this message translates to:
  /// **'启动时打开页面'**
  String get settingsStartup;

  /// No description provided for @libraryRemember.
  ///
  /// In zh, this message translates to:
  /// **'记住每个媒体库上次打开的标签页'**
  String get libraryRemember;

  /// No description provided for @libraryHideViews.
  ///
  /// In zh, this message translates to:
  /// **'隐藏媒体库'**
  String get libraryHideViews;

  /// No description provided for @libraryHideResume.
  ///
  /// In zh, this message translates to:
  /// **'隐藏继续观看'**
  String get libraryHideResume;

  /// No description provided for @libraryHideHero.
  ///
  /// In zh, this message translates to:
  /// **'隐藏每日推荐'**
  String get libraryHideHero;

  /// No description provided for @libraryDetail.
  ///
  /// In zh, this message translates to:
  /// **'详情页'**
  String get libraryDetail;

  /// No description provided for @libraryTitle.
  ///
  /// In zh, this message translates to:
  /// **'标题样式'**
  String get libraryTitle;

  /// No description provided for @libraryLogo.
  ///
  /// In zh, this message translates to:
  /// **'优先显示 Logo'**
  String get libraryLogo;

  /// No description provided for @libraryText.
  ///
  /// In zh, this message translates to:
  /// **'仅显示文字'**
  String get libraryText;

  /// No description provided for @libraryBackdrop.
  ///
  /// In zh, this message translates to:
  /// **'单集详情页背景图'**
  String get libraryBackdrop;

  /// No description provided for @libraryEpisode.
  ///
  /// In zh, this message translates to:
  /// **'优先单集'**
  String get libraryEpisode;

  /// No description provided for @librarySeries.
  ///
  /// In zh, this message translates to:
  /// **'优先整剧'**
  String get librarySeries;

  /// No description provided for @libraryChapters.
  ///
  /// In zh, this message translates to:
  /// **'显示章节'**
  String get libraryChapters;

  /// No description provided for @libraryArtwork.
  ///
  /// In zh, this message translates to:
  /// **'海报与图片'**
  String get libraryArtwork;

  /// No description provided for @libraryRating.
  ///
  /// In zh, this message translates to:
  /// **'显示评分'**
  String get libraryRating;

  /// No description provided for @libraryHideCount.
  ///
  /// In zh, this message translates to:
  /// **'隐藏未观看集数角标'**
  String get libraryHideCount;

  /// No description provided for @libraryQuality.
  ///
  /// In zh, this message translates to:
  /// **'图片质量'**
  String get libraryQuality;

  /// No description provided for @qualityLow.
  ///
  /// In zh, this message translates to:
  /// **'低'**
  String get qualityLow;

  /// No description provided for @qualityMedium.
  ///
  /// In zh, this message translates to:
  /// **'中'**
  String get qualityMedium;

  /// No description provided for @qualityHigh.
  ///
  /// In zh, this message translates to:
  /// **'高'**
  String get qualityHigh;

  /// No description provided for @qualityOriginal.
  ///
  /// In zh, this message translates to:
  /// **'原图'**
  String get qualityOriginal;

  /// No description provided for @searchSpecs.
  ///
  /// In zh, this message translates to:
  /// **'在搜索结果中显示视频规格'**
  String get searchSpecs;

  /// No description provided for @searchSpecsHint.
  ///
  /// In zh, this message translates to:
  /// **'有相关信息时，在海报上显示分辨率、HDR 或杜比视界等标签。'**
  String get searchSpecsHint;

  /// No description provided for @searchKeep.
  ///
  /// In zh, this message translates to:
  /// **'记录最近搜索'**
  String get searchKeep;

  /// No description provided for @recentSearches.
  ///
  /// In zh, this message translates to:
  /// **'最近搜索'**
  String get recentSearches;

  /// No description provided for @cacheFirst.
  ///
  /// In zh, this message translates to:
  /// **'优先显示缓存数据'**
  String get cacheFirst;

  /// No description provided for @cacheFirstHint.
  ///
  /// In zh, this message translates to:
  /// **'打开页面时先显示上次保存的内容，随后更新。'**
  String get cacheFirstHint;

  /// No description provided for @cacheData.
  ///
  /// In zh, this message translates to:
  /// **'数据缓存'**
  String get cacheData;

  /// No description provided for @cacheImages.
  ///
  /// In zh, this message translates to:
  /// **'图片缓存'**
  String get cacheImages;

  /// No description provided for @cacheDataDays.
  ///
  /// In zh, this message translates to:
  /// **'数据缓存保留时间'**
  String get cacheDataDays;

  /// No description provided for @cacheImageDays.
  ///
  /// In zh, this message translates to:
  /// **'图片缓存保留时间'**
  String get cacheImageDays;

  /// No description provided for @cacheDays.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天'**
  String cacheDays(int days);

  /// No description provided for @cacheForever.
  ///
  /// In zh, this message translates to:
  /// **'永不过期'**
  String get cacheForever;

  /// No description provided for @cacheFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法访问缓存，请稍后重试。'**
  String get cacheFailed;

  /// No description provided for @settingsAboutPlayer.
  ///
  /// In zh, this message translates to:
  /// **'关于 Seal Player'**
  String get settingsAboutPlayer;

  /// No description provided for @settingsOperations.
  ///
  /// In zh, this message translates to:
  /// **'操作与截图'**
  String get settingsOperations;

  /// No description provided for @settingsPlayCache.
  ///
  /// In zh, this message translates to:
  /// **'播放缓存'**
  String get settingsPlayCache;

  /// No description provided for @settingsWatchSync.
  ///
  /// In zh, this message translates to:
  /// **'观影记录同步'**
  String get settingsWatchSync;

  /// No description provided for @settingsNavOperations.
  ///
  /// In zh, this message translates to:
  /// **'操作与截图'**
  String get settingsNavOperations;

  /// No description provided for @settingsNavWatchSync.
  ///
  /// In zh, this message translates to:
  /// **'观影记录同步'**
  String get settingsNavWatchSync;

  /// No description provided for @settingsNavBackup.
  ///
  /// In zh, this message translates to:
  /// **'备份与还原'**
  String get settingsNavBackup;

  /// No description provided for @settingsNavPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放配置'**
  String get settingsNavPlayback;

  /// No description provided for @settingsNavPlayCache.
  ///
  /// In zh, this message translates to:
  /// **'播放缓存'**
  String get settingsNavPlayCache;

  /// No description provided for @settingsNavAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于 Seal Player'**
  String get settingsNavAbout;

  /// No description provided for @settingsSeek.
  ///
  /// In zh, this message translates to:
  /// **'快进与快退'**
  String get settingsSeek;

  /// No description provided for @settingsForward.
  ///
  /// In zh, this message translates to:
  /// **'快进时间'**
  String get settingsForward;

  /// No description provided for @settingsRewind.
  ///
  /// In zh, this message translates to:
  /// **'快退时间'**
  String get settingsRewind;

  /// No description provided for @settingsHoldRate.
  ///
  /// In zh, this message translates to:
  /// **'长按右方向键时的倍速'**
  String get settingsHoldRate;

  /// No description provided for @settingsAutoplay.
  ///
  /// In zh, this message translates to:
  /// **'自动连播下一集'**
  String get settingsAutoplay;

  /// No description provided for @settingsCountdown.
  ///
  /// In zh, this message translates to:
  /// **'连播倒计时'**
  String get settingsCountdown;

  /// No description provided for @settingsVolume.
  ///
  /// In zh, this message translates to:
  /// **'音量'**
  String get settingsVolume;

  /// No description provided for @settingsVolumeMax.
  ///
  /// In zh, this message translates to:
  /// **'音量上限'**
  String get settingsVolumeMax;

  /// No description provided for @settingsVolumeStep.
  ///
  /// In zh, this message translates to:
  /// **'滚轮和方向键每次调整'**
  String get settingsVolumeStep;

  /// No description provided for @settingsSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{value} 秒'**
  String settingsSeconds(int value);

  /// No description provided for @settingsCacheMB.
  ///
  /// In zh, this message translates to:
  /// **'最大内存缓存'**
  String get settingsCacheMB;

  /// No description provided for @settingsCacheSecs.
  ///
  /// In zh, this message translates to:
  /// **'最大缓存时长'**
  String get settingsCacheSecs;

  /// No description provided for @settingsTraktEnabled.
  ///
  /// In zh, this message translates to:
  /// **'同步到 {service}'**
  String settingsTraktEnabled(String service);

  /// No description provided for @settingsWatchedAt.
  ///
  /// In zh, this message translates to:
  /// **'标记为已观看的进度'**
  String get settingsWatchedAt;

  /// No description provided for @settingsVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get settingsVideo;

  /// No description provided for @settingsDecode.
  ///
  /// In zh, this message translates to:
  /// **'解码方式'**
  String get settingsDecode;

  /// No description provided for @decodeSafe.
  ///
  /// In zh, this message translates to:
  /// **'自动硬解'**
  String get decodeSafe;

  /// No description provided for @decodeHardware.
  ///
  /// In zh, this message translates to:
  /// **'强制硬解'**
  String get decodeHardware;

  /// No description provided for @decodeCopy.
  ///
  /// In zh, this message translates to:
  /// **'显存拷贝兼容'**
  String get decodeCopy;

  /// No description provided for @decodeSoftware.
  ///
  /// In zh, this message translates to:
  /// **'纯软件解码'**
  String get decodeSoftware;

  /// No description provided for @decodeHint.
  ///
  /// In zh, this message translates to:
  /// **'遇到花屏或黑屏时，可尝试显存拷贝兼容或纯软件解码。'**
  String get decodeHint;

  /// No description provided for @settingsRenderer.
  ///
  /// In zh, this message translates to:
  /// **'视频输出驱动'**
  String get settingsRenderer;

  /// No description provided for @renderModern.
  ///
  /// In zh, this message translates to:
  /// **'现代渲染'**
  String get renderModern;

  /// No description provided for @renderCompatibility.
  ///
  /// In zh, this message translates to:
  /// **'传统兼容'**
  String get renderCompatibility;

  /// No description provided for @settingsHDR.
  ///
  /// In zh, this message translates to:
  /// **'HDR 画面直通'**
  String get settingsHDR;

  /// No description provided for @settingsHDRHint.
  ///
  /// In zh, this message translates to:
  /// **'在支持 HDR 的屏幕上使用，请先在 Windows 中开启 HDR。'**
  String get settingsHDRHint;

  /// No description provided for @settingsStereo.
  ///
  /// In zh, this message translates to:
  /// **'强制输出立体声'**
  String get settingsStereo;

  /// No description provided for @settingsStereoHint.
  ///
  /// In zh, this message translates to:
  /// **'将多声道声音混合成左右两个声道。开启后会暂停音频直通。'**
  String get settingsStereoHint;

  /// No description provided for @settingsFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'播放时默认全屏'**
  String get settingsFullscreen;

  /// No description provided for @settingsVersions.
  ///
  /// In zh, this message translates to:
  /// **'首选版本'**
  String get settingsVersions;

  /// No description provided for @settingsVersionsHint.
  ///
  /// In zh, this message translates to:
  /// **'每行一个关键词，越靠前越优先。用 /…/ 表示正则表达式。手动选过的版本优先，其余影片没有匹配时播放默认版本。'**
  String get settingsVersionsHint;

  /// No description provided for @settingsSecond.
  ///
  /// In zh, this message translates to:
  /// **'在详情页选择次字幕'**
  String get settingsSecond;

  /// No description provided for @settingsSecondLanguage.
  ///
  /// In zh, this message translates to:
  /// **'首选次字幕语言'**
  String get settingsSecondLanguage;

  /// No description provided for @settingsSkipButton.
  ///
  /// In zh, this message translates to:
  /// **'显示跳过按钮'**
  String get settingsSkipButton;

  /// No description provided for @settingsSkipAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动跳过'**
  String get settingsSkipAuto;

  /// No description provided for @settingsMarkers.
  ///
  /// In zh, this message translates to:
  /// **'显示章节标记'**
  String get settingsMarkers;

  /// No description provided for @settingsFast.
  ///
  /// In zh, this message translates to:
  /// **'低质量视频解码'**
  String get settingsFast;

  /// No description provided for @settingsFastHint.
  ///
  /// In zh, this message translates to:
  /// **'降低部分解码工作量，适合播放卡顿的设备。'**
  String get settingsFastHint;

  /// No description provided for @settingsStretch.
  ///
  /// In zh, this message translates to:
  /// **'拉伸图形字幕以匹配画面'**
  String get settingsStretch;

  /// No description provided for @settingsStretchHint.
  ///
  /// In zh, this message translates to:
  /// **'缩放画面后，图形字幕也会随画面调整。'**
  String get settingsStretchHint;

  /// No description provided for @settingsPlayerLog.
  ///
  /// In zh, this message translates to:
  /// **'记录播放器详细日志'**
  String get settingsPlayerLog;

  /// No description provided for @settingsPlayerLogHint.
  ///
  /// In zh, this message translates to:
  /// **'排查播放问题时开启。下次播放起生效，日志保存在应用日志目录。'**
  String get settingsPlayerLogHint;

  /// No description provided for @settingsOpenLogs.
  ///
  /// In zh, this message translates to:
  /// **'打开日志目录'**
  String get settingsOpenLogs;

  /// No description provided for @settingsSubPreview.
  ///
  /// In zh, this message translates to:
  /// **'星光映在海面上'**
  String get settingsSubPreview;

  /// No description provided for @settingsAss.
  ///
  /// In zh, this message translates to:
  /// **'覆盖 ASS / SSA 字幕样式'**
  String get settingsAss;

  /// No description provided for @assOriginal.
  ///
  /// In zh, this message translates to:
  /// **'不覆盖'**
  String get assOriginal;

  /// No description provided for @assScale.
  ///
  /// In zh, this message translates to:
  /// **'仅缩放'**
  String get assScale;

  /// No description provided for @assStyle.
  ///
  /// In zh, this message translates to:
  /// **'覆盖样式'**
  String get assStyle;

  /// No description provided for @assForce.
  ///
  /// In zh, this message translates to:
  /// **'强制覆盖'**
  String get assForce;

  /// No description provided for @assPlain.
  ///
  /// In zh, this message translates to:
  /// **'移除特效'**
  String get assPlain;

  /// No description provided for @settingsOnlineLanguage.
  ///
  /// In zh, this message translates to:
  /// **'默认在线搜索语言'**
  String get settingsOnlineLanguage;

  /// No description provided for @danmakuAppearance.
  ///
  /// In zh, this message translates to:
  /// **'弹幕样式'**
  String get danmakuAppearance;

  /// No description provided for @danmakuLayout.
  ///
  /// In zh, this message translates to:
  /// **'行数与间距'**
  String get danmakuLayout;

  /// No description provided for @danmakuMaxScroll.
  ///
  /// In zh, this message translates to:
  /// **'滚动弹幕最大行数'**
  String get danmakuMaxScroll;

  /// No description provided for @danmakuMaxTop.
  ///
  /// In zh, this message translates to:
  /// **'顶部弹幕最大行数'**
  String get danmakuMaxTop;

  /// No description provided for @danmakuMaxBottom.
  ///
  /// In zh, this message translates to:
  /// **'底部弹幕最大行数'**
  String get danmakuMaxBottom;

  /// No description provided for @danmakuSpacing.
  ///
  /// In zh, this message translates to:
  /// **'行间距'**
  String get danmakuSpacing;

  /// No description provided for @danmakuSyncSpeed.
  ///
  /// In zh, this message translates to:
  /// **'弹幕速度跟随播放倍速'**
  String get danmakuSyncSpeed;

  /// No description provided for @danmakuBadRegex.
  ///
  /// In zh, this message translates to:
  /// **'有些正则表达式写法有误，已跳过。请检查斜线内的内容。'**
  String get danmakuBadRegex;

  /// No description provided for @danmakuMatchSettings.
  ///
  /// In zh, this message translates to:
  /// **'弹幕匹配'**
  String get danmakuMatchSettings;

  /// No description provided for @danmakuRemember.
  ///
  /// In zh, this message translates to:
  /// **'记住手动选择的弹幕'**
  String get danmakuRemember;

  /// No description provided for @danmakuForget.
  ///
  /// In zh, this message translates to:
  /// **'清除已记住的弹幕匹配'**
  String get danmakuForget;

  /// No description provided for @danmakuForgot.
  ///
  /// In zh, this message translates to:
  /// **'已清除所有手动匹配。'**
  String get danmakuForgot;

  /// No description provided for @danmakuForgetFailed.
  ///
  /// In zh, this message translates to:
  /// **'清除匹配失败，请重试。'**
  String get danmakuForgetFailed;

  /// No description provided for @danmakuConvert.
  ///
  /// In zh, this message translates to:
  /// **'简繁体转换'**
  String get danmakuConvert;

  /// No description provided for @danmakuUnchanged.
  ///
  /// In zh, this message translates to:
  /// **'不转换'**
  String get danmakuUnchanged;

  /// No description provided for @danmakuSimplified.
  ///
  /// In zh, this message translates to:
  /// **'转为简体'**
  String get danmakuSimplified;

  /// No description provided for @danmakuTraditional.
  ///
  /// In zh, this message translates to:
  /// **'转为繁体'**
  String get danmakuTraditional;

  /// No description provided for @danmakuSources.
  ///
  /// In zh, this message translates to:
  /// **'弹幕来源'**
  String get danmakuSources;

  /// No description provided for @danmakuSourcesHint.
  ///
  /// In zh, this message translates to:
  /// **'按列表顺序尝试已启用的来源。自定义来源需兼容弹弹play，密钥仅供默认来源使用。'**
  String get danmakuSourcesHint;

  /// No description provided for @danmakuSourceAddress.
  ///
  /// In zh, this message translates to:
  /// **'弹幕服务地址'**
  String get danmakuSourceAddress;

  /// No description provided for @danmakuDefaultSource.
  ///
  /// In zh, this message translates to:
  /// **'弹弹play（默认）'**
  String get danmakuDefaultSource;

  /// No description provided for @danmakuRestoreSource.
  ///
  /// In zh, this message translates to:
  /// **'添加默认来源'**
  String get danmakuRestoreSource;

  /// No description provided for @danmakuSourceDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'这个地址已在列表中。'**
  String get danmakuSourceDuplicate;

  /// No description provided for @danmakuSourceInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请填写完整的 HTTP 或 HTTPS 地址，去掉登录信息、问号和井号后的内容。'**
  String get danmakuSourceInvalid;

  /// No description provided for @danmakuNoSources.
  ///
  /// In zh, this message translates to:
  /// **'请先在“设置 > 弹幕”中启用一个弹幕来源。'**
  String get danmakuNoSources;

  /// No description provided for @danmakuMoveUp.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get danmakuMoveUp;

  /// No description provided for @danmakuMoveDown.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get danmakuMoveDown;

  /// No description provided for @danmakuCredentials.
  ///
  /// In zh, this message translates to:
  /// **'弹弹play 密钥'**
  String get danmakuCredentials;

  /// No description provided for @languageSimplifiedChinese.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get languageSimplifiedChinese;

  /// No description provided for @languageTraditionalChinese.
  ///
  /// In zh, this message translates to:
  /// **'繁体中文'**
  String get languageTraditionalChinese;

  /// No description provided for @languageEnglish.
  ///
  /// In zh, this message translates to:
  /// **'英语'**
  String get languageEnglish;

  /// No description provided for @languageJapanese.
  ///
  /// In zh, this message translates to:
  /// **'日语'**
  String get languageJapanese;

  /// No description provided for @languageKorean.
  ///
  /// In zh, this message translates to:
  /// **'韩语'**
  String get languageKorean;

  /// No description provided for @settingsOnlineLanguageHint.
  ///
  /// In zh, this message translates to:
  /// **'OpenSubtitles 会按所选语言搜索。ASSRT 会列出所有语言的结果。'**
  String get settingsOnlineLanguageHint;

  /// No description provided for @syncRegistrationPending.
  ///
  /// In zh, this message translates to:
  /// **'暂未开放，应用注册申请正在审核中。'**
  String get syncRegistrationPending;

  /// No description provided for @settingsAdapter.
  ///
  /// In zh, this message translates to:
  /// **'D3D11 渲染显卡'**
  String get settingsAdapter;

  /// No description provided for @settingsRememberZoom.
  ///
  /// In zh, this message translates to:
  /// **'记忆画面缩放模式'**
  String get settingsRememberZoom;

  /// No description provided for @videoZoom.
  ///
  /// In zh, this message translates to:
  /// **'画面缩放与比例'**
  String get videoZoom;

  /// No description provided for @videoFit.
  ///
  /// In zh, this message translates to:
  /// **'适应窗口'**
  String get videoFit;

  /// No description provided for @videoFill.
  ///
  /// In zh, this message translates to:
  /// **'填充裁切'**
  String get videoFill;

  /// No description provided for @videoStretch.
  ///
  /// In zh, this message translates to:
  /// **'拉伸铺满'**
  String get videoStretch;

  /// No description provided for @diskCacheLimit.
  ///
  /// In zh, this message translates to:
  /// **'最大磁盘缓存大小（GB）'**
  String get diskCacheLimit;

  /// No description provided for @diskCacheDir.
  ///
  /// In zh, this message translates to:
  /// **'磁盘缓存目录'**
  String get diskCacheDir;

  /// No description provided for @diskCacheHint.
  ///
  /// In zh, this message translates to:
  /// **'设为 0 即关闭。播放大文件时可用磁盘缓冲，方便回看。缓存随播放结束清理，无法用于离线播放。'**
  String get diskCacheHint;

  /// No description provided for @diskCacheUsed.
  ///
  /// In zh, this message translates to:
  /// **'磁盘缓存占用'**
  String get diskCacheUsed;

  /// No description provided for @diskCacheClear.
  ///
  /// In zh, this message translates to:
  /// **'清空磁盘缓存'**
  String get diskCacheClear;

  /// No description provided for @diskCacheBusy.
  ///
  /// In zh, this message translates to:
  /// **'部分文件正在使用，已跳过。'**
  String get diskCacheBusy;

  /// No description provided for @settingsSeekPreview.
  ///
  /// In zh, this message translates to:
  /// **'进度条预览缩略图'**
  String get settingsSeekPreview;

  /// No description provided for @settingsSeekPreviewHint.
  ///
  /// In zh, this message translates to:
  /// **'悬停或拖动时显示预览。需要 Emby 服务器已生成缩略图。'**
  String get settingsSeekPreviewHint;

  /// No description provided for @danmakuExact.
  ///
  /// In zh, this message translates to:
  /// **'精准匹配（文件前 16 MB 校验）'**
  String get danmakuExact;

  /// No description provided for @danmakuExactHint.
  ///
  /// In zh, this message translates to:
  /// **'额外读取视频开头 16 MB，帮助识别番剧和集数。匹配失败时会按片名搜索。'**
  String get danmakuExactHint;

  /// No description provided for @danmakuHeat.
  ///
  /// In zh, this message translates to:
  /// **'进度条弹幕热力图'**
  String get danmakuHeat;

  /// No description provided for @settingsPreloadNext.
  ///
  /// In zh, this message translates to:
  /// **'预加载下一集'**
  String get settingsPreloadNext;

  /// No description provided for @preloadNextHint.
  ///
  /// In zh, this message translates to:
  /// **'临近片尾时提前获取下一集的播放信息，缩短切集等待时间。'**
  String get preloadNextHint;

  /// No description provided for @desktopShortcut.
  ///
  /// In zh, this message translates to:
  /// **'创建桌面快捷方式'**
  String get desktopShortcut;

  /// No description provided for @createShortcut.
  ///
  /// In zh, this message translates to:
  /// **'创建快捷方式'**
  String get createShortcut;

  /// No description provided for @shortcutCreated.
  ///
  /// In zh, this message translates to:
  /// **'已在桌面创建 Seal Player 快捷方式。'**
  String get shortcutCreated;

  /// No description provided for @shortcutFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法创建桌面快捷方式。'**
  String get shortcutFailed;

  /// No description provided for @oauthAccepted.
  ///
  /// In zh, this message translates to:
  /// **'已授权'**
  String get oauthAccepted;

  /// No description provided for @oauthDenied.
  ///
  /// In zh, this message translates to:
  /// **'已拒绝'**
  String get oauthDenied;

  /// No description provided for @oauthFailed.
  ///
  /// In zh, this message translates to:
  /// **'授权失败'**
  String get oauthFailed;

  /// No description provided for @oauthReceived.
  ///
  /// In zh, this message translates to:
  /// **'已收到授权'**
  String get oauthReceived;

  /// No description provided for @oauthCancelled.
  ///
  /// In zh, this message translates to:
  /// **'你取消了授权'**
  String get oauthCancelled;

  /// No description provided for @oauthInvalid.
  ///
  /// In zh, this message translates to:
  /// **'无法完成授权'**
  String get oauthInvalid;

  /// No description provided for @oauthRetry.
  ///
  /// In zh, this message translates to:
  /// **'如需连接此服务，请返回 Seal Player 再试一次。'**
  String get oauthRetry;

  /// No description provided for @oauthClose.
  ///
  /// In zh, this message translates to:
  /// **'现在可以关闭此标签页了。'**
  String get oauthClose;

  /// No description provided for @settingsFolderError.
  ///
  /// In zh, this message translates to:
  /// **'无法打开文件夹，请检查路径和访问权限。'**
  String get settingsFolderError;

  /// No description provided for @settingsUnsaved.
  ///
  /// In zh, this message translates to:
  /// **'有未保存的更改'**
  String get settingsUnsaved;

  /// No description provided for @settingsSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get settingsSaved;

  /// No description provided for @settingsSaveError.
  ///
  /// In zh, this message translates to:
  /// **'保存失败，请重试。'**
  String get settingsSaveError;

  /// No description provided for @searchClearHistory.
  ///
  /// In zh, this message translates to:
  /// **'清空历史'**
  String get searchClearHistory;

  /// No description provided for @searchRemoveHistory.
  ///
  /// In zh, this message translates to:
  /// **'删除这条搜索记录'**
  String get searchRemoveHistory;

  /// No description provided for @searchInProgress.
  ///
  /// In zh, this message translates to:
  /// **'正在搜索'**
  String get searchInProgress;

  /// No description provided for @offlineCloseTitle.
  ///
  /// In zh, this message translates to:
  /// **'还有影片正在下载'**
  String get offlineCloseTitle;

  /// No description provided for @offlineCloseBody.
  ///
  /// In zh, this message translates to:
  /// **'要在后台继续下载，还是暂停下载并退出？'**
  String get offlineCloseBody;

  /// No description provided for @offlineTray.
  ///
  /// In zh, this message translates to:
  /// **'最小化到托盘继续下载'**
  String get offlineTray;

  /// No description provided for @offlineExit.
  ///
  /// In zh, this message translates to:
  /// **'暂停下载并退出'**
  String get offlineExit;

  /// No description provided for @offlineHidden.
  ///
  /// In zh, this message translates to:
  /// **'正在后台继续下载，点击托盘图标可返回。'**
  String get offlineHidden;

  /// No description provided for @offlineCompleted.
  ///
  /// In zh, this message translates to:
  /// **'下载完成'**
  String get offlineCompleted;

  /// No description provided for @offlineAllCompleted.
  ///
  /// In zh, this message translates to:
  /// **'全部下载完成'**
  String get offlineAllCompleted;

  /// No description provided for @offlineDirectory.
  ///
  /// In zh, this message translates to:
  /// **'下载保存目录'**
  String get offlineDirectory;

  /// No description provided for @offlineDirectoryHint.
  ///
  /// In zh, this message translates to:
  /// **'更改目录只对新下载生效。已有的影片仍从原目录播放。'**
  String get offlineDirectoryHint;

  /// No description provided for @offlineSlots.
  ///
  /// In zh, this message translates to:
  /// **'最大同时下载数'**
  String get offlineSlots;

  /// No description provided for @offlineSlotsHint.
  ///
  /// In zh, this message translates to:
  /// **'默认一次下载 1 个文件，减少被服务器限速的可能。'**
  String get offlineSlotsHint;

  /// No description provided for @offlineLimit.
  ///
  /// In zh, this message translates to:
  /// **'限制下载速度'**
  String get offlineLimit;

  /// No description provided for @offlineRate.
  ///
  /// In zh, this message translates to:
  /// **'下载总限速（MB/s）'**
  String get offlineRate;

  /// No description provided for @offlineDefaultSubtitles.
  ///
  /// In zh, this message translates to:
  /// **'默认同时下载外挂字幕'**
  String get offlineDefaultSubtitles;

  /// No description provided for @offlineCloseAction.
  ///
  /// In zh, this message translates to:
  /// **'有下载任务时关闭窗口'**
  String get offlineCloseAction;

  /// No description provided for @offlineStart.
  ///
  /// In zh, this message translates to:
  /// **'开始下载'**
  String get offlineStart;

  /// No description provided for @offlineChooseVersion.
  ///
  /// In zh, this message translates to:
  /// **'选择片源版本（已同步详情页选择）'**
  String get offlineChooseVersion;

  /// No description provided for @offlineResources.
  ///
  /// In zh, this message translates to:
  /// **'离线伴随资源'**
  String get offlineResources;

  /// No description provided for @offlineSubtitles.
  ///
  /// In zh, this message translates to:
  /// **'同时下载外挂字幕'**
  String get offlineSubtitles;

  /// No description provided for @offlineArtwork.
  ///
  /// In zh, this message translates to:
  /// **'保存封面、背景图与章节标记'**
  String get offlineArtwork;

  /// No description provided for @offlineSaveTo.
  ///
  /// In zh, this message translates to:
  /// **'保存目录：{path}'**
  String offlineSaveTo(Object path);

  /// No description provided for @offlineSpaceLeft.
  ///
  /// In zh, this message translates to:
  /// **'剩余 {size}'**
  String offlineSpaceLeft(Object size);

  /// No description provided for @offlineBatch.
  ///
  /// In zh, this message translates to:
  /// **'批量离线下载'**
  String get offlineBatch;

  /// No description provided for @offlineSeason.
  ///
  /// In zh, this message translates to:
  /// **'下载本季'**
  String get offlineSeason;

  /// No description provided for @offlineUnwatched.
  ///
  /// In zh, this message translates to:
  /// **'仅选未看'**
  String get offlineUnwatched;

  /// No description provided for @offlineSelectSeason.
  ///
  /// In zh, this message translates to:
  /// **'全选可下'**
  String get offlineSelectSeason;

  /// No description provided for @offlineClear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get offlineClear;

  /// No description provided for @offlineEpisodeSaved.
  ///
  /// In zh, this message translates to:
  /// **'已离线'**
  String get offlineEpisodeSaved;

  /// No description provided for @offlineEpisodeProgress.
  ///
  /// In zh, this message translates to:
  /// **'观看至 {percent}%'**
  String offlineEpisodeProgress(Object percent);

  /// No description provided for @offlineVersionPolicy.
  ///
  /// In zh, this message translates to:
  /// **'版本策略：跟随「播放版本偏好」'**
  String get offlineVersionPolicy;

  /// No description provided for @offlineSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 集'**
  String offlineSelected(int count);

  /// No description provided for @offlineEstimate.
  ///
  /// In zh, this message translates to:
  /// **'约 {size}'**
  String offlineEstimate(Object size);

  /// No description provided for @offlineAddToQueue.
  ///
  /// In zh, this message translates to:
  /// **'加入下载队列'**
  String get offlineAddToQueue;

  /// No description provided for @offlineLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法获取影片信息，请重试。'**
  String get offlineLoadFailed;

  /// No description provided for @offlineNoEpisodes.
  ///
  /// In zh, this message translates to:
  /// **'暂时没有可下载的剧集。'**
  String get offlineNoEpisodes;

  /// No description provided for @offlineLongPath.
  ///
  /// In zh, this message translates to:
  /// **'目录路径太长，请选择更短的路径。'**
  String get offlineLongPath;

  /// No description provided for @offlineCenter.
  ///
  /// In zh, this message translates to:
  /// **'离线中心'**
  String get offlineCenter;

  /// No description provided for @offlineOpen.
  ///
  /// In zh, this message translates to:
  /// **'打开离线中心（管理全部已下载）'**
  String get offlineOpen;

  /// No description provided for @offlineAvailable.
  ///
  /// In zh, this message translates to:
  /// **'支持断网本地播放'**
  String get offlineAvailable;

  /// No description provided for @offlineSettings.
  ///
  /// In zh, this message translates to:
  /// **'下载设置'**
  String get offlineSettings;

  /// No description provided for @offlineOpenFolder.
  ///
  /// In zh, this message translates to:
  /// **'打开下载目录'**
  String get offlineOpenFolder;

  /// No description provided for @offlineStorage.
  ///
  /// In zh, this message translates to:
  /// **'离线占用 {size}'**
  String offlineStorage(Object size);

  /// No description provided for @offlineSummary.
  ///
  /// In zh, this message translates to:
  /// **'{titles} 部 · {files} 文件'**
  String offlineSummary(int titles, int files);

  /// No description provided for @offlineClearFilters.
  ///
  /// In zh, this message translates to:
  /// **'清空筛选'**
  String get offlineClearFilters;

  /// No description provided for @offlineShowHidden.
  ///
  /// In zh, this message translates to:
  /// **'显示隐藏媒体（仅影响离线下载）'**
  String get offlineShowHidden;

  /// No description provided for @offlineHideHidden.
  ///
  /// In zh, this message translates to:
  /// **'隐藏私密媒体（仅影响离线下载）'**
  String get offlineHideHidden;

  /// No description provided for @offlineQueueHint.
  ///
  /// In zh, this message translates to:
  /// **'最多同时下载 {count} 个文件 · 切换代理节点后自动断点续传'**
  String offlineQueueHint(int count);

  /// No description provided for @offlineLocalPlay.
  ///
  /// In zh, this message translates to:
  /// **'本地播放'**
  String get offlineLocalPlay;

  /// No description provided for @offlineContinue.
  ///
  /// In zh, this message translates to:
  /// **'续播'**
  String get offlineContinue;

  /// No description provided for @offlineFrom.
  ///
  /// In zh, this message translates to:
  /// **'来自：{server}'**
  String offlineFrom(Object server);

  /// No description provided for @offlineAudio.
  ///
  /// In zh, this message translates to:
  /// **'内封 {count} 条音轨'**
  String offlineAudio(int count);

  /// No description provided for @offlineSeries.
  ///
  /// In zh, this message translates to:
  /// **'剧集 · 已离线 {count} 集'**
  String offlineSeries(int count);

  /// No description provided for @offlineWatchedTo.
  ///
  /// In zh, this message translates to:
  /// **'观看至 {time}'**
  String offlineWatchedTo(Object time);

  /// No description provided for @offlineWatched.
  ///
  /// In zh, this message translates to:
  /// **'已看完'**
  String get offlineWatched;

  /// No description provided for @offlineManageSeries.
  ///
  /// In zh, this message translates to:
  /// **'展开逐集管理与播放'**
  String get offlineManageSeries;

  /// No description provided for @offlineExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开'**
  String get offlineExpand;

  /// No description provided for @offlineCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get offlineCollapse;

  /// No description provided for @offlineDownloads.
  ///
  /// In zh, this message translates to:
  /// **'离线下载'**
  String get offlineDownloads;

  /// No description provided for @offlinePlay.
  ///
  /// In zh, this message translates to:
  /// **'离线播放'**
  String get offlinePlay;

  /// No description provided for @offlineRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近已下载（可断网播放）'**
  String get offlineRecent;

  /// No description provided for @offlineRunning.
  ///
  /// In zh, this message translates to:
  /// **'正在下载 ({count})'**
  String offlineRunning(int count);

  /// No description provided for @offlineTimeLeft.
  ///
  /// In zh, this message translates to:
  /// **'剩余约 {duration}'**
  String offlineTimeLeft(Object duration);

  /// No description provided for @offlineMinutesSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分 {seconds} 秒'**
  String offlineMinutesSeconds(int minutes, int seconds);

  /// No description provided for @offlineWaiting.
  ///
  /// In zh, this message translates to:
  /// **'队列等待中'**
  String get offlineWaiting;

  /// No description provided for @offlineQueuePosition.
  ///
  /// In zh, this message translates to:
  /// **'排队 #{position}'**
  String offlineQueuePosition(int position);

  /// No description provided for @offlineSubtitleCount.
  ///
  /// In zh, this message translates to:
  /// **'含 {count} 条外挂字幕'**
  String offlineSubtitleCount(int count);

  /// No description provided for @offlineDriveFree.
  ///
  /// In zh, this message translates to:
  /// **'{drive} 盘剩余 {size}'**
  String offlineDriveFree(Object drive, Object size);

  /// No description provided for @offlineDiskFree.
  ///
  /// In zh, this message translates to:
  /// **'磁盘剩余 {size}'**
  String offlineDiskFree(Object size);

  /// No description provided for @offlineEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'在电影或剧集详情页点击下载，即可断网本地播放，联网后自动回传进度。'**
  String get offlineEmptyHint;

  /// No description provided for @offlineTasks.
  ///
  /// In zh, this message translates to:
  /// **'下载任务 ({count})'**
  String offlineTasks(int count);

  /// No description provided for @offlineDone.
  ///
  /// In zh, this message translates to:
  /// **'已下载'**
  String get offlineDone;

  /// No description provided for @offlineActive.
  ///
  /// In zh, this message translates to:
  /// **'下载中'**
  String get offlineActive;

  /// No description provided for @offlineQueued.
  ///
  /// In zh, this message translates to:
  /// **'排队中'**
  String get offlineQueued;

  /// No description provided for @offlinePaused.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get offlinePaused;

  /// No description provided for @offlineConnecting.
  ///
  /// In zh, this message translates to:
  /// **'重新连接中'**
  String get offlineConnecting;

  /// No description provided for @offlineVerifying.
  ///
  /// In zh, this message translates to:
  /// **'正在检查文件'**
  String get offlineVerifying;

  /// No description provided for @offlineFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载失败'**
  String get offlineFailed;

  /// No description provided for @offlineMissing.
  ///
  /// In zh, this message translates to:
  /// **'本地文件缺失'**
  String get offlineMissing;

  /// No description provided for @offlineRemove.
  ///
  /// In zh, this message translates to:
  /// **'清理记录'**
  String get offlineRemove;

  /// No description provided for @offlineCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消下载'**
  String get offlineCancel;

  /// No description provided for @offlineDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除本地文件'**
  String get offlineDelete;

  /// No description provided for @offlineConfirmDelete.
  ///
  /// In zh, this message translates to:
  /// **'确定删除这部影片的本地文件和下载记录吗？'**
  String get offlineConfirmDelete;

  /// No description provided for @offlineConfirmCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消后将删除已下载的部分。'**
  String get offlineConfirmCancel;

  /// No description provided for @offlinePause.
  ///
  /// In zh, this message translates to:
  /// **'暂停下载'**
  String get offlinePause;

  /// No description provided for @offlineResume.
  ///
  /// In zh, this message translates to:
  /// **'继续下载'**
  String get offlineResume;

  /// No description provided for @offlinePauseAll.
  ///
  /// In zh, this message translates to:
  /// **'全部暂停'**
  String get offlinePauseAll;

  /// No description provided for @offlineResumeAll.
  ///
  /// In zh, this message translates to:
  /// **'全部继续'**
  String get offlineResumeAll;

  /// No description provided for @offlineEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有离线影片'**
  String get offlineEmpty;

  /// No description provided for @offlineNoTasks.
  ///
  /// In zh, this message translates to:
  /// **'当前没有下载任务'**
  String get offlineNoTasks;

  /// No description provided for @offlineSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索已下载的影片'**
  String get offlineSearch;

  /// No description provided for @offlineAll.
  ///
  /// In zh, this message translates to:
  /// **'全部服务器'**
  String get offlineAll;

  /// No description provided for @offlineNoResults.
  ///
  /// In zh, this message translates to:
  /// **'没有找到匹配的影片'**
  String get offlineNoResults;

  /// No description provided for @offlinePending.
  ///
  /// In zh, this message translates to:
  /// **'进度待回传'**
  String get offlinePending;

  /// No description provided for @offlineSynced.
  ///
  /// In zh, this message translates to:
  /// **'进度已同步'**
  String get offlineSynced;

  /// No description provided for @offlineSync.
  ///
  /// In zh, this message translates to:
  /// **'立即同步进度'**
  String get offlineSync;

  /// No description provided for @offlineUsed.
  ///
  /// In zh, this message translates to:
  /// **'本地已占'**
  String get offlineUsed;

  /// No description provided for @offlineFree.
  ///
  /// In zh, this message translates to:
  /// **'剩余空间'**
  String get offlineFree;

  /// No description provided for @offlineSpace.
  ///
  /// In zh, this message translates to:
  /// **'空间不足。请清理磁盘或更换下载目录，并预留 512 MB。'**
  String get offlineSpace;

  /// No description provided for @offlineFat.
  ///
  /// In zh, this message translates to:
  /// **'这个磁盘无法保存 4 GB 或更大的文件，请换一个磁盘。'**
  String get offlineFat;

  /// No description provided for @offlineDisk.
  ///
  /// In zh, this message translates to:
  /// **'无法访问下载目录，请检查磁盘和文件夹权限。'**
  String get offlineDisk;

  /// No description provided for @offlineUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'暂不支持直播或纯 HLS 分片流离线下载。'**
  String get offlineUnsupported;

  /// No description provided for @offlineInvalid.
  ///
  /// In zh, this message translates to:
  /// **'收到的文件无法播放，请重试或换个版本。'**
  String get offlineInvalid;

  /// No description provided for @offlineSizeError.
  ///
  /// In zh, this message translates to:
  /// **'文件大小与预期不符，请重试。'**
  String get offlineSizeError;

  /// No description provided for @offlineNetwork.
  ///
  /// In zh, this message translates to:
  /// **'连接中断，请检查网络后重试。'**
  String get offlineNetwork;

  /// No description provided for @offlineSource.
  ///
  /// In zh, this message translates to:
  /// **'找不到这个版本，请检查服务器或重新选择版本。'**
  String get offlineSource;

  /// No description provided for @offlineBusy.
  ///
  /// In zh, this message translates to:
  /// **'影片正在播放，请先停止播放。'**
  String get offlineBusy;

  /// No description provided for @offlineUnknown.
  ///
  /// In zh, this message translates to:
  /// **'暂时未知'**
  String get offlineUnknown;

  /// No description provided for @offlineEnter.
  ///
  /// In zh, this message translates to:
  /// **'进入离线模式'**
  String get offlineEnter;

  /// No description provided for @offlinePlaybackError.
  ///
  /// In zh, this message translates to:
  /// **'无法播放本地文件。请检查下载目录或重新下载。'**
  String get offlinePlaybackError;

  /// No description provided for @trayHidden.
  ///
  /// In zh, this message translates to:
  /// **'已收起到系统托盘，点击托盘图标可重新打开。'**
  String get trayHidden;

  /// No description provided for @navDiscover.
  ///
  /// In zh, this message translates to:
  /// **'探索'**
  String get navDiscover;

  /// No description provided for @seerrMovies.
  ///
  /// In zh, this message translates to:
  /// **'电影'**
  String get seerrMovies;

  /// No description provided for @seerrTv.
  ///
  /// In zh, this message translates to:
  /// **'电视节目'**
  String get seerrTv;

  /// No description provided for @seerrRequests.
  ///
  /// In zh, this message translates to:
  /// **'请求'**
  String get seerrRequests;

  /// No description provided for @seerrMovie.
  ///
  /// In zh, this message translates to:
  /// **'电影'**
  String get seerrMovie;

  /// No description provided for @seerrWatch.
  ///
  /// In zh, this message translates to:
  /// **'去观看'**
  String get seerrWatch;

  /// No description provided for @seerrLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法加载，请稍后重试。'**
  String get seerrLoadFailed;

  /// No description provided for @seerrAvailable.
  ///
  /// In zh, this message translates to:
  /// **'已入库'**
  String get seerrAvailable;

  /// No description provided for @seerrPartial.
  ///
  /// In zh, this message translates to:
  /// **'部分可用'**
  String get seerrPartial;

  /// No description provided for @seerrProcessing.
  ///
  /// In zh, this message translates to:
  /// **'处理中'**
  String get seerrProcessing;

  /// No description provided for @seerrPending.
  ///
  /// In zh, this message translates to:
  /// **'待审批'**
  String get seerrPending;

  /// No description provided for @seerrFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get seerrFailed;

  /// No description provided for @seerrDeclined.
  ///
  /// In zh, this message translates to:
  /// **'已拒绝'**
  String get seerrDeclined;

  /// No description provided for @seerrRequest.
  ///
  /// In zh, this message translates to:
  /// **'发起请求'**
  String get seerrRequest;

  /// No description provided for @seerrRequest4k.
  ///
  /// In zh, this message translates to:
  /// **'请求 4K'**
  String get seerrRequest4k;

  /// No description provided for @seerrSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索电影、电视节目...'**
  String get seerrSearchHint;

  /// No description provided for @seerrSetup.
  ///
  /// In zh, this message translates to:
  /// **'尚未配置 Seerr 求片地址'**
  String get seerrSetup;

  /// No description provided for @seerrSetupHint.
  ///
  /// In zh, this message translates to:
  /// **'为「{name}」添加 Seerr 地址，即可用当前 Emby 账号探索新片、发起请求并查看审批进度。'**
  String seerrSetupHint(Object name);

  /// No description provided for @seerrEditServer.
  ///
  /// In zh, this message translates to:
  /// **'前往服务器设置'**
  String get seerrEditServer;

  /// No description provided for @seerrVerify.
  ///
  /// In zh, this message translates to:
  /// **'验证 Emby 账号'**
  String get seerrVerify;

  /// No description provided for @seerrVerifyHint.
  ///
  /// In zh, this message translates to:
  /// **'请输入当前账号的 Emby 密码。密码会加密保存在这台电脑上，之后 Seerr 会自动登录。'**
  String get seerrVerifyHint;

  /// No description provided for @seerrVerifyAction.
  ///
  /// In zh, this message translates to:
  /// **'验证并登录'**
  String get seerrVerifyAction;

  /// No description provided for @seerrVerifyRejected.
  ///
  /// In zh, this message translates to:
  /// **'无法登录 Seerr，请核对账号和密码。'**
  String get seerrVerifyRejected;

  /// No description provided for @seerrConnectionHint.
  ///
  /// In zh, this message translates to:
  /// **'请检查 Seerr 地址和网络连接。'**
  String get seerrConnectionHint;

  /// No description provided for @discoverSearchScope.
  ///
  /// In zh, this message translates to:
  /// **'探索库'**
  String get discoverSearchScope;

  /// No description provided for @seerrConnected.
  ///
  /// In zh, this message translates to:
  /// **'已连接'**
  String get seerrConnected;

  /// No description provided for @seerrModerator.
  ///
  /// In zh, this message translates to:
  /// **'可审批请求'**
  String get seerrModerator;

  /// No description provided for @seerrRecentMedia.
  ///
  /// In zh, this message translates to:
  /// **'最新添加'**
  String get seerrRecentMedia;

  /// No description provided for @seerrRecentRequests.
  ///
  /// In zh, this message translates to:
  /// **'最新请求'**
  String get seerrRecentRequests;

  /// No description provided for @seerrSeeRequests.
  ///
  /// In zh, this message translates to:
  /// **'查看全部请求'**
  String get seerrSeeRequests;

  /// No description provided for @seerrTrending.
  ///
  /// In zh, this message translates to:
  /// **'热门趋势'**
  String get seerrTrending;

  /// No description provided for @seerrPopularMovies.
  ///
  /// In zh, this message translates to:
  /// **'热门电影'**
  String get seerrPopularMovies;

  /// No description provided for @seerrUpcomingMovies.
  ///
  /// In zh, this message translates to:
  /// **'即将上映电影'**
  String get seerrUpcomingMovies;

  /// No description provided for @seerrPopularShows.
  ///
  /// In zh, this message translates to:
  /// **'热门剧集'**
  String get seerrPopularShows;

  /// No description provided for @seerrUpcomingShows.
  ///
  /// In zh, this message translates to:
  /// **'即将播出剧集'**
  String get seerrUpcomingShows;

  /// No description provided for @seerrMore.
  ///
  /// In zh, this message translates to:
  /// **'查看详情'**
  String get seerrMore;

  /// No description provided for @seerrNoTitles.
  ///
  /// In zh, this message translates to:
  /// **'没有找到影片'**
  String get seerrNoTitles;

  /// No description provided for @seerrTryFilters.
  ///
  /// In zh, this message translates to:
  /// **'换一种类型试试看。'**
  String get seerrTryFilters;

  /// No description provided for @seerrTryQuery.
  ///
  /// In zh, this message translates to:
  /// **'试试其他片名或更短的关键词。'**
  String get seerrTryQuery;

  /// No description provided for @seerrSearchTitle.
  ///
  /// In zh, this message translates to:
  /// **'搜索结果 · {term}'**
  String seerrSearchTitle(Object term);

  /// No description provided for @seerrSortPopularity.
  ///
  /// In zh, this message translates to:
  /// **'人气最高'**
  String get seerrSortPopularity;

  /// No description provided for @seerrSortRating.
  ///
  /// In zh, this message translates to:
  /// **'评分最高'**
  String get seerrSortRating;

  /// No description provided for @seerrSortNew.
  ///
  /// In zh, this message translates to:
  /// **'最新上映'**
  String get seerrSortNew;

  /// No description provided for @seerrSortOld.
  ///
  /// In zh, this message translates to:
  /// **'最早上映'**
  String get seerrSortOld;

  /// No description provided for @seerrBackPage.
  ///
  /// In zh, this message translates to:
  /// **'上一页'**
  String get seerrBackPage;

  /// No description provided for @seerrNextPage.
  ///
  /// In zh, this message translates to:
  /// **'下一页'**
  String get seerrNextPage;

  /// No description provided for @seerrWatchNotFound.
  ///
  /// In zh, this message translates to:
  /// **'当前账号无法观看这部影片，请检查媒体库或访问权限。'**
  String get seerrWatchNotFound;

  /// No description provided for @seerrWatchFound.
  ///
  /// In zh, this message translates to:
  /// **'原来的链接已失效，已在媒体库中找到这部影片。'**
  String get seerrWatchFound;

  /// No description provided for @seerrRequestEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有请求'**
  String get seerrRequestEmpty;

  /// No description provided for @seerrRequestEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'选择喜欢的电影或电视节目即可发起请求。'**
  String get seerrRequestEmptyHint;

  /// No description provided for @seerrConfigTitle.
  ///
  /// In zh, this message translates to:
  /// **'Seerr 求片地址（可选）'**
  String get seerrConfigTitle;

  /// No description provided for @seerrConfigAccount.
  ///
  /// In zh, this message translates to:
  /// **'使用当前 Emby 账号登录'**
  String get seerrConfigAccount;

  /// No description provided for @seerrConfigExample.
  ///
  /// In zh, this message translates to:
  /// **'例如 https://seerr.example.com'**
  String get seerrConfigExample;

  /// No description provided for @seerrConfigTrust.
  ///
  /// In zh, this message translates to:
  /// **'忽略此服务的证书错误'**
  String get seerrConfigTrust;

  /// No description provided for @seerrConfigNetwork.
  ///
  /// In zh, this message translates to:
  /// **'沿用此服务器的网络设置'**
  String get seerrConfigNetwork;

  /// No description provided for @seerrConfigPrivacy.
  ///
  /// In zh, this message translates to:
  /// **'仅填写你信任的地址。密码会加密保存在本机，用于自动登录 Seerr。'**
  String get seerrConfigPrivacy;

  /// No description provided for @seerrConfigInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请填写有效的 Seerr 地址，例如 https://example.com/seerr。'**
  String get seerrConfigInvalid;

  /// No description provided for @seerrConfigPassword.
  ///
  /// In zh, this message translates to:
  /// **'请返回上页填写 Emby 密码，再登录 Seerr。'**
  String get seerrConfigPassword;

  /// No description provided for @seerrConfigRejected.
  ///
  /// In zh, this message translates to:
  /// **'Seerr 登录失败。请确认此账号可以使用 Emby 登录 Seerr。'**
  String get seerrConfigRejected;

  /// No description provided for @seerrConfigUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法连接到 Seerr，请检查求片地址和网络设置。'**
  String get seerrConfigUnavailable;

  /// No description provided for @seerrConfigCertificate.
  ///
  /// In zh, this message translates to:
  /// **'Seerr 的证书不受信任。请核实地址和证书后重试。'**
  String get seerrConfigCertificate;

  /// No description provided for @seerrConfigConnected.
  ///
  /// In zh, this message translates to:
  /// **'Emby 和 Seerr 登录成功。保存后将自动续期。'**
  String get seerrConfigConnected;

  /// No description provided for @seerrReqAllTypes.
  ///
  /// In zh, this message translates to:
  /// **'全部类型'**
  String get seerrReqAllTypes;

  /// No description provided for @seerrReqScopeManage.
  ///
  /// In zh, this message translates to:
  /// **'可查看和管理所有人的请求'**
  String get seerrReqScopeManage;

  /// No description provided for @seerrReqScopeView.
  ///
  /// In zh, this message translates to:
  /// **'可查看所有人的请求'**
  String get seerrReqScopeView;

  /// No description provided for @seerrReqScopeMine.
  ///
  /// In zh, this message translates to:
  /// **'仅显示我的请求'**
  String get seerrReqScopeMine;

  /// No description provided for @seerrReqEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有符合条件的请求'**
  String get seerrReqEmpty;

  /// No description provided for @seerrReqStatus.
  ///
  /// In zh, this message translates to:
  /// **'状态'**
  String get seerrReqStatus;

  /// No description provided for @seerrReqMine.
  ///
  /// In zh, this message translates to:
  /// **'当前账号'**
  String get seerrReqMine;

  /// No description provided for @seerrReqNoActions.
  ///
  /// In zh, this message translates to:
  /// **'暂无可用操作'**
  String get seerrReqNoActions;

  /// No description provided for @seerrReqApprove.
  ///
  /// In zh, this message translates to:
  /// **'批准'**
  String get seerrReqApprove;

  /// No description provided for @seerrReqDecline.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get seerrReqDecline;

  /// No description provided for @seerrReqEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get seerrReqEdit;

  /// No description provided for @seerrReqDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除记录'**
  String get seerrReqDelete;

  /// No description provided for @seerrReqCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消请求'**
  String get seerrReqCancel;

  /// No description provided for @seerrReqKeep.
  ///
  /// In zh, this message translates to:
  /// **'保留请求'**
  String get seerrReqKeep;

  /// No description provided for @seerrReqConfirmDelete.
  ///
  /// In zh, this message translates to:
  /// **'确定要删除这条请求记录吗？删除后无法恢复。'**
  String get seerrReqConfirmDelete;

  /// No description provided for @seerrReqConfirmCancel.
  ///
  /// In zh, this message translates to:
  /// **'确定要取消这条请求吗？'**
  String get seerrReqConfirmCancel;

  /// No description provided for @seerrReqApproved.
  ///
  /// In zh, this message translates to:
  /// **'已批准请求'**
  String get seerrReqApproved;

  /// No description provided for @seerrReqDeclined.
  ///
  /// In zh, this message translates to:
  /// **'已拒绝请求'**
  String get seerrReqDeclined;

  /// No description provided for @seerrReqRetried.
  ///
  /// In zh, this message translates to:
  /// **'已重新提交请求'**
  String get seerrReqRetried;

  /// No description provided for @seerrReqDeleted.
  ///
  /// In zh, this message translates to:
  /// **'已删除请求记录'**
  String get seerrReqDeleted;

  /// No description provided for @seerrReqCancelled.
  ///
  /// In zh, this message translates to:
  /// **'已取消请求'**
  String get seerrReqCancelled;

  /// No description provided for @seerrReqSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存修改'**
  String get seerrReqSaved;

  /// No description provided for @seerrReqSavedAndApproved.
  ///
  /// In zh, this message translates to:
  /// **'已保存修改并批准请求'**
  String get seerrReqSavedAndApproved;

  /// No description provided for @seerrReqSubmitted.
  ///
  /// In zh, this message translates to:
  /// **'已提交请求'**
  String get seerrReqSubmitted;

  /// No description provided for @seerrReqActionFailed.
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请刷新请求列表后重试。'**
  String get seerrReqActionFailed;

  /// No description provided for @seerrReqSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'未能保存修改，请检查选择后重试。'**
  String get seerrReqSaveFailed;

  /// No description provided for @seerrReqApprovalFailed.
  ///
  /// In zh, this message translates to:
  /// **'已保存修改，但批准失败。请在请求列表中重试。'**
  String get seerrReqApprovalFailed;

  /// No description provided for @seerrReqSubmitFailed.
  ///
  /// In zh, this message translates to:
  /// **'提交失败，请检查请求额度和影片状态后重试。'**
  String get seerrReqSubmitFailed;

  /// No description provided for @seerrReqUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前无法请求此版本。请刷新后查看入库和请求状态。'**
  String get seerrReqUnavailable;

  /// No description provided for @seerrReqEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑请求'**
  String get seerrReqEditTitle;

  /// No description provided for @seerrReqCreateMovie.
  ///
  /// In zh, this message translates to:
  /// **'发起电影请求'**
  String get seerrReqCreateMovie;

  /// No description provided for @seerrReqCreateTv.
  ///
  /// In zh, this message translates to:
  /// **'发起剧集请求'**
  String get seerrReqCreateTv;

  /// No description provided for @seerrReqSelectSeasons.
  ///
  /// In zh, this message translates to:
  /// **'选择要请求的季'**
  String get seerrReqSelectSeasons;

  /// No description provided for @seerrReqSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选可请求的季'**
  String get seerrReqSelectAll;

  /// No description provided for @seerrReqClear.
  ///
  /// In zh, this message translates to:
  /// **'清空选择'**
  String get seerrReqClear;

  /// No description provided for @seerrReqResolution.
  ///
  /// In zh, this message translates to:
  /// **'清晰度'**
  String get seerrReqResolution;

  /// No description provided for @seerrReqStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get seerrReqStandard;

  /// No description provided for @seerrReqAdvanced.
  ///
  /// In zh, this message translates to:
  /// **'高级选项'**
  String get seerrReqAdvanced;

  /// No description provided for @seerrReqService.
  ///
  /// In zh, this message translates to:
  /// **'目标服务器'**
  String get seerrReqService;

  /// No description provided for @seerrReqQuality.
  ///
  /// In zh, this message translates to:
  /// **'质量配置'**
  String get seerrReqQuality;

  /// No description provided for @seerrReqRoot.
  ///
  /// In zh, this message translates to:
  /// **'根目录'**
  String get seerrReqRoot;

  /// No description provided for @seerrReqLanguage.
  ///
  /// In zh, this message translates to:
  /// **'语言配置'**
  String get seerrReqLanguage;

  /// No description provided for @seerrReqServicesFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法加载服务器配置，请重试。'**
  String get seerrReqServicesFailed;

  /// No description provided for @seerrReqNoServices.
  ///
  /// In zh, this message translates to:
  /// **'此版本暂无可选服务器，将使用默认配置。'**
  String get seerrReqNoServices;

  /// No description provided for @seerrReqSave.
  ///
  /// In zh, this message translates to:
  /// **'保存修改'**
  String get seerrReqSave;

  /// No description provided for @seerrReqSaveApprove.
  ///
  /// In zh, this message translates to:
  /// **'保存并批准'**
  String get seerrReqSaveApprove;

  /// No description provided for @seerrReqSubmit.
  ///
  /// In zh, this message translates to:
  /// **'提交请求'**
  String get seerrReqSubmit;

  /// No description provided for @seerrDetailUntitled.
  ///
  /// In zh, this message translates to:
  /// **'未命名影片'**
  String get seerrDetailUntitled;

  /// No description provided for @seerrDetailRemaining.
  ///
  /// In zh, this message translates to:
  /// **'请求剩余季'**
  String get seerrDetailRemaining;

  /// No description provided for @seerrDetailNotRequested.
  ///
  /// In zh, this message translates to:
  /// **'未请求'**
  String get seerrDetailNotRequested;

  /// No description provided for @seerrDetailWatch4k.
  ///
  /// In zh, this message translates to:
  /// **'在 Seal Player 中观看 4K 版'**
  String get seerrDetailWatch4k;

  /// No description provided for @seerrDetailSeasons.
  ///
  /// In zh, this message translates to:
  /// **'季信息与入库状态'**
  String get seerrDetailSeasons;

  /// No description provided for @seerrDetailLocked.
  ///
  /// In zh, this message translates to:
  /// **'已入库或已请求的季会自动锁定'**
  String get seerrDetailLocked;

  /// No description provided for @seerrDetailSpecials.
  ///
  /// In zh, this message translates to:
  /// **'特别篇'**
  String get seerrDetailSpecials;

  /// No description provided for @seerrDetailSeason.
  ///
  /// In zh, this message translates to:
  /// **'第 {number} 季'**
  String seerrDetailSeason(int number);

  /// No description provided for @seerrDetailSeasonCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 季'**
  String seerrDetailSeasonCount(int count);

  /// No description provided for @seerrDetailEpisode.
  ///
  /// In zh, this message translates to:
  /// **'第 {number} 集'**
  String seerrDetailEpisode(int number);

  /// No description provided for @seerrDetailRecommended.
  ///
  /// In zh, this message translates to:
  /// **'相关推荐'**
  String get seerrDetailRecommended;

  /// No description provided for @seerrDetailStandard.
  ///
  /// In zh, this message translates to:
  /// **'普通版'**
  String get seerrDetailStandard;

  /// No description provided for @seerrDetailUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'未入库'**
  String get seerrDetailUnavailable;

  /// No description provided for @seerrDetailRequested.
  ///
  /// In zh, this message translates to:
  /// **'已请求'**
  String get seerrDetailRequested;

  /// No description provided for @seerrDetailPartial.
  ///
  /// In zh, this message translates to:
  /// **'部分入库'**
  String get seerrDetailPartial;

  /// No description provided for @seerrDetailOverview.
  ///
  /// In zh, this message translates to:
  /// **'简介'**
  String get seerrDetailOverview;

  /// No description provided for @seerrDetailCast.
  ///
  /// In zh, this message translates to:
  /// **'演员阵容'**
  String get seerrDetailCast;

  /// No description provided for @seerrDetailCreator.
  ///
  /// In zh, this message translates to:
  /// **'创作人'**
  String get seerrDetailCreator;

  /// No description provided for @seerrDetailEditor.
  ///
  /// In zh, this message translates to:
  /// **'剪辑'**
  String get seerrDetailEditor;

  /// No description provided for @seerrDetailScreenplay.
  ///
  /// In zh, this message translates to:
  /// **'剧本'**
  String get seerrDetailScreenplay;

  /// No description provided for @seerrDetailStory.
  ///
  /// In zh, this message translates to:
  /// **'故事'**
  String get seerrDetailStory;

  /// No description provided for @seerrDetailExecutiveProducer.
  ///
  /// In zh, this message translates to:
  /// **'执行制片人'**
  String get seerrDetailExecutiveProducer;

  /// No description provided for @seerrDetailCoProducer.
  ///
  /// In zh, this message translates to:
  /// **'联合制片人'**
  String get seerrDetailCoProducer;

  /// No description provided for @seerrDetailFullCrew.
  ///
  /// In zh, this message translates to:
  /// **'查看全部主创'**
  String get seerrDetailFullCrew;

  /// No description provided for @seerrDetailKeywords.
  ///
  /// In zh, this message translates to:
  /// **'关键词'**
  String get seerrDetailKeywords;

  /// No description provided for @seerrDetailOriginalTitle.
  ///
  /// In zh, this message translates to:
  /// **'原名'**
  String get seerrDetailOriginalTitle;

  /// No description provided for @seerrDetailReleaseStatus.
  ///
  /// In zh, this message translates to:
  /// **'发行状态'**
  String get seerrDetailReleaseStatus;

  /// No description provided for @seerrDetailAirStatus.
  ///
  /// In zh, this message translates to:
  /// **'播出状态'**
  String get seerrDetailAirStatus;

  /// No description provided for @seerrDetailReleaseDate.
  ///
  /// In zh, this message translates to:
  /// **'上映日期'**
  String get seerrDetailReleaseDate;

  /// No description provided for @seerrDetailFirstAirDate.
  ///
  /// In zh, this message translates to:
  /// **'首播日期'**
  String get seerrDetailFirstAirDate;

  /// No description provided for @seerrDetailLastAirDate.
  ///
  /// In zh, this message translates to:
  /// **'末次播出'**
  String get seerrDetailLastAirDate;

  /// No description provided for @seerrDetailBudget.
  ///
  /// In zh, this message translates to:
  /// **'预算'**
  String get seerrDetailBudget;

  /// No description provided for @seerrDetailRevenue.
  ///
  /// In zh, this message translates to:
  /// **'票房'**
  String get seerrDetailRevenue;

  /// No description provided for @seerrDetailOriginalLanguage.
  ///
  /// In zh, this message translates to:
  /// **'原始语言'**
  String get seerrDetailOriginalLanguage;

  /// No description provided for @seerrDetailCountries.
  ///
  /// In zh, this message translates to:
  /// **'制作国家'**
  String get seerrDetailCountries;

  /// No description provided for @seerrDetailCompanies.
  ///
  /// In zh, this message translates to:
  /// **'制作公司'**
  String get seerrDetailCompanies;

  /// No description provided for @seerrDetailCollection.
  ///
  /// In zh, this message translates to:
  /// **'所属合集'**
  String get seerrDetailCollection;

  /// No description provided for @seerrDetailNetworks.
  ///
  /// In zh, this message translates to:
  /// **'电视网'**
  String get seerrDetailNetworks;

  /// No description provided for @seerrDetailStreaming.
  ///
  /// In zh, this message translates to:
  /// **'订阅平台'**
  String get seerrDetailStreaming;

  /// No description provided for @seerrDetailTotalEpisodes.
  ///
  /// In zh, this message translates to:
  /// **'总集数'**
  String get seerrDetailTotalEpisodes;

  /// No description provided for @seerrDetailLatestEpisode.
  ///
  /// In zh, this message translates to:
  /// **'最近一集'**
  String get seerrDetailLatestEpisode;

  /// No description provided for @seerrDetailEpisodeRuntime.
  ///
  /// In zh, this message translates to:
  /// **'每集 {minutes} 分钟'**
  String seerrDetailEpisodeRuntime(int minutes);

  /// No description provided for @seerrDetailReleased.
  ///
  /// In zh, this message translates to:
  /// **'已上映'**
  String get seerrDetailReleased;

  /// No description provided for @seerrDetailReturning.
  ///
  /// In zh, this message translates to:
  /// **'连载中'**
  String get seerrDetailReturning;

  /// No description provided for @seerrDetailEnded.
  ///
  /// In zh, this message translates to:
  /// **'已完结'**
  String get seerrDetailEnded;

  /// No description provided for @seerrDetailCanceled.
  ///
  /// In zh, this message translates to:
  /// **'已取消'**
  String get seerrDetailCanceled;

  /// No description provided for @seerrDetailPlanned.
  ///
  /// In zh, this message translates to:
  /// **'筹备中'**
  String get seerrDetailPlanned;

  /// No description provided for @seerrDetailInProduction.
  ///
  /// In zh, this message translates to:
  /// **'制作中'**
  String get seerrDetailInProduction;

  /// No description provided for @seerrDetailPostProduction.
  ///
  /// In zh, this message translates to:
  /// **'后期制作中'**
  String get seerrDetailPostProduction;

  /// No description provided for @seerrDetailPilot.
  ///
  /// In zh, this message translates to:
  /// **'试播'**
  String get seerrDetailPilot;

  /// No description provided for @seerrDetailRumored.
  ///
  /// In zh, this message translates to:
  /// **'传闻中'**
  String get seerrDetailRumored;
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
    'that was used.',
  );
}
