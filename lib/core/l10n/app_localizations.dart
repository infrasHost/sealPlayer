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
  /// **'{count} 项目'**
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
  /// **'此服务器账号已移除。'**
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

  /// No description provided for @panelEnable.
  ///
  /// In zh, this message translates to:
  /// **'启用本机面板'**
  String get panelEnable;

  /// No description provided for @panelHint.
  ///
  /// In zh, this message translates to:
  /// **'在默认浏览器中打开，授权 30 分钟。停止面板不会停止播放。'**
  String get panelHint;

  /// No description provided for @panelOpen.
  ///
  /// In zh, this message translates to:
  /// **'打开面板'**
  String get panelOpen;

  /// No description provided for @panelStop.
  ///
  /// In zh, this message translates to:
  /// **'停止面板'**
  String get panelStop;

  /// No description provided for @panelCode.
  ///
  /// In zh, this message translates to:
  /// **'浏览器一次性配对码'**
  String get panelCode;

  /// No description provided for @panelPaired.
  ///
  /// In zh, this message translates to:
  /// **'浏览器已配对。重新打开可为新标签页配对。'**
  String get panelPaired;

  /// No description provided for @panelError.
  ///
  /// In zh, this message translates to:
  /// **'未能打开经验证的面板，请检查本地安装后重试。'**
  String get panelError;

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

  /// No description provided for @netProbeHint.
  ///
  /// In zh, this message translates to:
  /// **'测速通过候选节点访问固定的 HTTPS 地址。'**
  String get netProbeHint;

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
  /// **'订阅下载失败（HTTP {status}）。请向订阅服务商核对链接是否有效。'**
  String netSubHttp(int status);

  /// No description provided for @netSubTimeout.
  ///
  /// In zh, this message translates to:
  /// **'订阅下载超时。请重试或切换下载线路。'**
  String get netSubTimeout;

  /// No description provided for @netSubTls.
  ///
  /// In zh, this message translates to:
  /// **'订阅服务器的 TLS 握手失败。请核对系统时间和服务商证书。'**
  String get netSubTls;

  /// No description provided for @netSubDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载线路无法完成订阅请求。请检查网络或切换线路。'**
  String get netSubDownload;

  /// No description provided for @netSubRoute.
  ///
  /// In zh, this message translates to:
  /// **'未能启动或验证本地网络内核。请检查安装后重试。'**
  String get netSubRoute;

  /// No description provided for @netSubRedirect.
  ///
  /// In zh, this message translates to:
  /// **'订阅重定向无效、不安全或次数过多。请使用服务商提供的最终 HTTPS 链接。'**
  String get netSubRedirect;

  /// No description provided for @netSubSize.
  ///
  /// In zh, this message translates to:
  /// **'订阅超过 2 MiB 上限。请使用较小的订阅。'**
  String get netSubSize;

  /// No description provided for @netSubEncoding.
  ///
  /// In zh, this message translates to:
  /// **'订阅压缩格式不支持或数据已损坏。请使用未压缩或 gzip 格式。'**
  String get netSubEncoding;

  /// No description provided for @netSubDocument.
  ///
  /// In zh, this message translates to:
  /// **'订阅内容无法解析。请使用含节点列表的 Clash 订阅或节点链接列表。'**
  String get netSubDocument;

  /// No description provided for @netSubNodes.
  ///
  /// In zh, this message translates to:
  /// **'订阅已下载，但没有可导入的节点。请检查订阅格式、节点协议和传输选项。'**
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
  /// **'候选节点未通过 HTTPS 连通性验证。请重试或选择其他节点。'**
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

  /// No description provided for @netAutoHint.
  ///
  /// In zh, this message translates to:
  /// **'自动更新经当前节点依次刷新启用的订阅，不会自行改走救援线路。'**
  String get netAutoHint;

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
  /// **'请先添加订阅并选择节点。'**
  String get netNeedNode;

  /// No description provided for @netPlaying.
  ///
  /// In zh, this message translates to:
  /// **'此更改需要重启网络内核，请在停止播放后重试。'**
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
  /// **'正在启动并验证本机网络内核…'**
  String get netStarting;

  /// No description provided for @netError.
  ///
  /// In zh, this message translates to:
  /// **'本机网络内核启动或端口验证失败，未连接媒体库。'**
  String get netError;

  /// No description provided for @netSystemError.
  ///
  /// In zh, this message translates to:
  /// **'当前上游不可用或其规则无法准确映射，请选择其他连接方式。'**
  String get netSystemError;

  /// No description provided for @netFetchError.
  ///
  /// In zh, this message translates to:
  /// **'未加载到支持的节点。请核对 HTTPS 地址、订阅格式和下载线路。'**
  String get netFetchError;

  /// No description provided for @netEdit.
  ///
  /// In zh, this message translates to:
  /// **'更改连接方式'**
  String get netEdit;

  /// No description provided for @netActive.
  ///
  /// In zh, this message translates to:
  /// **'本机 mihomo 内核已就绪'**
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
  /// **'登录已失效。请在服务器页移除该服务器后重新登录。'**
  String get errorUnauthorized;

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

  /// No description provided for @loginSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'登录你的 Emby 服务器'**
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
  /// **'会删除本机保存的登录信息和线路。服务器上的观看记录不受影响。'**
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
  /// **'线路名称'**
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

  /// No description provided for @playerMore.
  ///
  /// In zh, this message translates to:
  /// **'更多播放工具'**
  String get playerMore;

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
  /// **'第二字幕'**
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
  /// **'加载较慢。可返回后在服务器页切换线路。'**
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
  /// **'还没有填这个来源的密钥。请到 设置 > 字幕与弹幕 填写。'**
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
  /// **'这些样式只作用于纯文本字幕（如 SRT）。ASS 特效字幕保持原样。'**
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
  /// **'第二字幕位置'**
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
  /// **'还没有填弹弹play 的 AppId 和 AppSecret。请到 设置 > 字幕与弹幕 填写。'**
  String get danmakuNeedsCredentials;

  /// No description provided for @danmakuLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在加载弹幕…'**
  String get danmakuLoading;

  /// No description provided for @danmakuLoaded.
  ///
  /// In zh, this message translates to:
  /// **'{title} · {count} 条'**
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
  /// **'用逗号或换行分隔'**
  String get danmakuKeywordsHint;

  /// No description provided for @settingsPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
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
  /// **'自定义 mpv 选项'**
  String get settingsMpvConf;

  /// No description provided for @settingsMpvConfHint.
  ///
  /// In zh, this message translates to:
  /// **'每行一个 名称=值，与 mpv.conf 写法相同。下次播放时生效。'**
  String get settingsMpvConfHint;

  /// No description provided for @settingsMpvConfIgnored.
  ///
  /// In zh, this message translates to:
  /// **'以下选项由应用控制，已忽略：{names}'**
  String settingsMpvConfIgnored(String names);

  /// No description provided for @settingsOnlineSub.
  ///
  /// In zh, this message translates to:
  /// **'在线字幕'**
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

  /// No description provided for @settingsDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'弹幕'**
  String get settingsDanmaku;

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
  /// **'密钥经 Windows DPAPI 加密后单独存放，不写入设置文件。'**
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
  /// **'应用'**
  String get settingsGroupApplication;

  /// No description provided for @settingsGroupPlayback.
  ///
  /// In zh, this message translates to:
  /// **'播放体验'**
  String get settingsGroupPlayback;

  /// No description provided for @settingsSubtitlesDanmaku.
  ///
  /// In zh, this message translates to:
  /// **'字幕与弹幕'**
  String get settingsSubtitlesDanmaku;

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
  /// **'Trakt、OpenSubtitles、ASSRT、弹弹play 和 WebDAV。'**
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
  /// **'登录后，每看完一部电影或一集，就把它记到你的 Trakt 观看历史。在详情页标记为已看时也会记录。'**
  String get traktHint;

  /// No description provided for @traktSignIn.
  ///
  /// In zh, this message translates to:
  /// **'登录 Trakt'**
  String get traktSignIn;

  /// No description provided for @traktSignOut.
  ///
  /// In zh, this message translates to:
  /// **'退出登录'**
  String get traktSignOut;

  /// No description provided for @traktSignedIn.
  ///
  /// In zh, this message translates to:
  /// **'已登录 Trakt'**
  String get traktSignedIn;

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
  /// **'浏览器会打开 Trakt 的登录页。在网页上完成后，回到这个窗口。'**
  String get traktBrowserSteps;

  /// No description provided for @traktSignInUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法启动本机登录监听。请改用设备码。'**
  String get traktSignInUnavailable;

  /// No description provided for @traktRequesting.
  ///
  /// In zh, this message translates to:
  /// **'正在向 Trakt 申请验证码…'**
  String get traktRequesting;

  /// No description provided for @traktSteps.
  ///
  /// In zh, this message translates to:
  /// **'在浏览器打开下面的网址，登录 Trakt 后输入这个验证码：'**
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
  /// **'Trakt 长时间没有响应。请重试。'**
  String get traktBrowserTimeout;

  /// No description provided for @traktFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法向 Trakt 申请验证码。请检查 Client ID 和网络后重试。'**
  String get traktFailed;

  /// No description provided for @backupHint.
  ///
  /// In zh, this message translates to:
  /// **'备份包含服务器和登录信息、应用设置，以及各项服务的密钥。不包含观看记录，观看记录保存在 Emby 服务器上。'**
  String get backupHint;

  /// No description provided for @backupPassword.
  ///
  /// In zh, this message translates to:
  /// **'备份密码（选填）'**
  String get backupPassword;

  /// No description provided for @backupPasswordHint.
  ///
  /// In zh, this message translates to:
  /// **'填了密码，备份文件会被加密；还原它时在这里填同一个密码。不填密码时，文件里的登录令牌和密钥没有加密，请妥善保管。'**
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
  /// **'还原会覆盖现有的服务器、设置和密钥，然后回到首页。'**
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
  /// **'版本 {version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutPlayer.
  ///
  /// In zh, this message translates to:
  /// **'播放核心：{version}'**
  String aboutPlayer(String version);

  /// No description provided for @settingsLogs.
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get settingsLogs;

  /// No description provided for @settingsLogsHint.
  ///
  /// In zh, this message translates to:
  /// **'日志里的令牌和密码已打码。反馈问题时请附上最新的日志文件。'**
  String get settingsLogsHint;

  /// No description provided for @settingsCache.
  ///
  /// In zh, this message translates to:
  /// **'缓存'**
  String get settingsCache;

  /// No description provided for @settingsCacheHint.
  ///
  /// In zh, this message translates to:
  /// **'删除缓存的图片和列表数据。登录信息和设置不受影响。'**
  String get settingsCacheHint;

  /// No description provided for @settingsClearCache.
  ///
  /// In zh, this message translates to:
  /// **'清除缓存'**
  String get settingsClearCache;

  /// No description provided for @settingsCacheCleared.
  ///
  /// In zh, this message translates to:
  /// **'缓存已清除。'**
  String get settingsCacheCleared;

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
  /// **'此版本没有内置 Trakt Client ID，暂时无法登录。'**
  String get traktNeedsClientId;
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
