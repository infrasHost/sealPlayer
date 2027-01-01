// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get libraryAll => '全部';

  @override
  String get libraryGenres => '类型';

  @override
  String get libraryTags => '标签';

  @override
  String get libraryFolders => '文件夹';

  @override
  String get libraryFilters => '筛选';

  @override
  String libraryItemCount(int count) {
    return '$count 项';
  }

  @override
  String get serverListPrefs => '列表显示偏好';

  @override
  String get serverMore => '更多操作';

  @override
  String get serverEdit => '编辑服务器';

  @override
  String get serverRemoveLocal => '从本机移除';

  @override
  String get listNameAsc => '名称升序';

  @override
  String get listNameDesc => '名称降序';

  @override
  String get listCompact => '紧凑列表';

  @override
  String get listStandard => '标准列表';

  @override
  String get serverAlias => '本机显示名称';

  @override
  String get serverPort => '端口';

  @override
  String get serverPath => '路径';

  @override
  String get serverLoginHint => '修改地址或账号需要重新登录，不回填原密码。';

  @override
  String get serverUrlInvalid => '请输入有效的 HTTP 或 HTTPS 地址、端口和路径。';

  @override
  String get serverEditConflict => '账号已变更或已存在。请重新打开该记录，或使用“添加服务器”。';

  @override
  String get maximizeWindow => '最大化';

  @override
  String get refreshPage => '刷新当前页';

  @override
  String get searchAllServers => '搜索全部服务器';

  @override
  String get cachedLibraries => '正在显示已缓存的媒体库';

  @override
  String get cachedHomeItems => '正在显示已缓存的媒体';

  @override
  String get accountUnavailable => '此账号已移除或隐藏。';

  @override
  String get switchSearchToAll => '当前仅搜索此服务器。点击搜索全部服务器。';

  @override
  String get switchSearchToCurrent => '当前搜索全部服务器。点击仅搜索此服务器。';

  @override
  String get searchCurrent => '搜索当前服务器';

  @override
  String get netSources => '订阅管理';

  @override
  String get netSourceLabel => '订阅名称';

  @override
  String get netAdd => '添加订阅';

  @override
  String get netEditSource => '编辑订阅';

  @override
  String get netDelete => '删除订阅';

  @override
  String get netDeleteHint => '删除当前订阅前，请先切换连接。';

  @override
  String get netSave => '保存';

  @override
  String get netRefresh => '立即更新';

  @override
  String get netVia => '更新线路';

  @override
  String get netCurrent => '当前连接';

  @override
  String get netInterval => '自动更新间隔';

  @override
  String get netEnabled => '参与自动更新';

  @override
  String get netNever => '关闭';

  @override
  String netHours(int hours) {
    return '$hours 小时';
  }

  @override
  String get netGroup => '节点分组';

  @override
  String get netAll => '所有节点';

  @override
  String get netFilter => '按节点名称筛选';

  @override
  String get netLatency => '测试延迟';

  @override
  String get netUse => '使用所选节点';

  @override
  String get netEmpty => '尚未添加订阅。';

  @override
  String get netNoMatches => '没有匹配的节点。';

  @override
  String netSummary(int count, int skipped) {
    return '可用节点 $count 个，格式不支持或超出数量限制 $skipped 个';
  }

  @override
  String get netSubHttp => '没能下载订阅，请向服务商确认链接是否有效。';

  @override
  String get netSubTimeout => '订阅下载超时。请重试或切换下载线路。';

  @override
  String get netSubTls => '无法安全连接订阅网站，请检查系统时间或联系服务商。';

  @override
  String get netSubDownload => '下载线路无法完成订阅请求。请检查网络或切换线路。';

  @override
  String get netSubRoute => '网络连接失败，请重新连接后再试。';

  @override
  String get netSubRedirect => '订阅链接跳转后无法安全下载，请向服务商索取直接下载链接。';

  @override
  String get netSubSize => '订阅超过 2 MiB 上限。请使用较小的订阅。';

  @override
  String get netSubEncoding => '无法打开订阅文件，请重新下载或向服务商索取未压缩的文件。';

  @override
  String get netSubDocument => '无法读取订阅，请使用包含节点的 Clash 订阅或节点链接列表。';

  @override
  String get netSubNodes => '这个订阅里没有可用的节点，请向服务商确认订阅格式。';

  @override
  String get netSubDuplicate => '这个订阅地址已存在。要重新下载，请选择已有订阅并更新。';

  @override
  String get netSubFull => '最多可保存 32 个订阅。请先移除不再使用的订阅。';

  @override
  String get netSubProbe => '无法通过这个节点联网，请重试或换一个节点。';

  @override
  String get netSubSave => '无法在本机保存网络配置。请检查磁盘空间和当前用户的写入权限。';

  @override
  String get netSubAddress => '订阅地址无效。请使用完整的 HTTPS 订阅链接。';

  @override
  String get netFailedKeep => '更改未生效，已保留原连接和订阅列表。';

  @override
  String get netDeferred => '当前节点有变动，将在播放结束后重新验证并更新。';

  @override
  String get netReplaced => '原节点已移除，已改用原分组内验证可用的节点。';

  @override
  String get netMissingGroup => '原节点已移除，原分组没有可用替代。仍在使用原列表。';

  @override
  String get netRoute => '出口模式';

  @override
  String get netSetupTitle => '设置网络连接';

  @override
  String get setupWelcome => '欢迎使用 Seal Player';

  @override
  String get netSetupIntro => '选择 Seal Player 的联网方式。确认之前不会登录或加载媒体库。';

  @override
  String get netMigrate => '请确认旧版代理设置。保存的服务器与登录状态不会改变。';

  @override
  String get netDirect => '直连';

  @override
  String get netSystem => '跟随系统代理';

  @override
  String get netSubscription => '通过内置代理';

  @override
  String get netInherit => '跟随主开关';

  @override
  String get netEmbyDefault => '跟随 Emby 默认出口';

  @override
  String get netServerExit => '此服务器的网络出口';

  @override
  String get netDefaultExit => '默认网络出口';

  @override
  String get netSystemOff => '系统代理已关闭，当前直连';

  @override
  String get netNeedNode => '请先在订阅管理中启用订阅并选择节点。';

  @override
  String get netInactive => '订阅已保存，尚未启用。';

  @override
  String get netActivate => '使用此订阅';

  @override
  String get netPlaying => '这项更改会中断播放，请停止播放后再试。';

  @override
  String get netManual => '使用手动上游代理';

  @override
  String get netUrl => 'HTTPS 订阅地址';

  @override
  String get netBootstrap => '首次下载订阅使用';

  @override
  String get netFetch => '获取节点';

  @override
  String get netChoose => '选择节点';

  @override
  String get netConnect => '确认并连接';

  @override
  String get netStarting => '正在连接网络…';

  @override
  String get netError => '网络连接失败，暂时无法打开媒体库。请重试或更改连接方式。';

  @override
  String get netSystemError => '无法使用当前系统代理，请检查 Windows 代理设置或换一种连接方式。';

  @override
  String get netFetchError => '没找到可用节点，请核对订阅链接或换一条下载线路。';

  @override
  String get netEdit => '更改连接方式';

  @override
  String get netActive => '网络已就绪';

  @override
  String get netInvalid => '未找到可用的网络配置，请重新选择连接方式。';

  @override
  String get netScope => '仅读取 Windows 代理设置，不改变其他应用的联网方式。';

  @override
  String get appTitle => 'Seal Player';

  @override
  String get navHome => '首页';

  @override
  String get navLibrary => '媒体库';

  @override
  String get navFavorites => '收藏';

  @override
  String get navSearch => '搜索';

  @override
  String get navServers => '服务器';

  @override
  String get navSettings => '设置';

  @override
  String get navDebugPlayer => '播放器调试';

  @override
  String get navCollapsePane => '收起导航';

  @override
  String get navExpandPane => '展开导航';

  @override
  String get navOpenPane => '导航菜单';

  @override
  String get settingsLanguage => '语言';

  @override
  String get settingsLanguageSystem => '跟随系统';

  @override
  String get seeAll => '查看全部';

  @override
  String get back => '返回';

  @override
  String get retry => '重试';

  @override
  String get cancel => '取消';

  @override
  String get switchRoute => '切换线路';

  @override
  String get errorUnauthorized => '请重新登录此账号以继续访问媒体库。';

  @override
  String get errorForbidden => '服务器拒绝访问，请检查账号权限。';

  @override
  String get signInAgain => '重新登录';

  @override
  String get signInAccountChanged => '服务器或账号与原记录不符，已保留原登录信息。';

  @override
  String get errorUnreachable => '连不上服务器。请检查网络，或切换到另一条线路。';

  @override
  String get errorCertificate => '服务器的证书不受信任。如果你信任这台服务器，可以在服务器列表里单独修改它的证书设置。';

  @override
  String errorServer(int code) {
    return '服务器返回了错误（$code）。请稍后重试。';
  }

  @override
  String get emptyList => '这里还没有内容';

  @override
  String get sortName => '标题';

  @override
  String get sortDateAdded => '加入日期';

  @override
  String get sortReleaseDate => '首映日期';

  @override
  String get sortRating => '社区评分';

  @override
  String get sortUpdated => '更新日期';

  @override
  String get sortCritics => '影评人评分';

  @override
  String get sortYear => '出品年份';

  @override
  String get sortOfficial => '官方评级';

  @override
  String get sortPlayed => '播放日期';

  @override
  String get sortRuntime => '播放时长';

  @override
  String get sortRandom => '随机';

  @override
  String get sortMenu => '排序';

  @override
  String get sortReverseHint => '再次选择当前排序项可反转顺序。';

  @override
  String get sortAscending => '升序，点击改为降序';

  @override
  String get sortDescending => '降序，点击改为升序';

  @override
  String get filterAllPlayStates => '全部';

  @override
  String get filterUnplayed => '未看';

  @override
  String get filterPlayed => '已看';

  @override
  String get filterAllGenres => '全部类型';

  @override
  String get filterAllYears => '全部年份';

  @override
  String get continueWatching => '继续观看';

  @override
  String latestIn(String library) {
    return '最新 · $library';
  }

  @override
  String get resume => '继续播放';

  @override
  String get rowScrollBack => '向左翻页';

  @override
  String get rowScrollForward => '向右翻页';

  @override
  String get play => '播放';

  @override
  String get details => '详情';

  @override
  String get viewDetails => '查看详情';

  @override
  String get episodeDetails => '当集详情';

  @override
  String get backToSeriesHome => '返回剧集首页';

  @override
  String get overviewExpand => '展开';

  @override
  String get overviewCollapse => '收起';

  @override
  String get kindMovies => '电影';

  @override
  String get kindSeries => '剧集';

  @override
  String get kindEpisodes => '单集';

  @override
  String get kindCollections => '合集';

  @override
  String get kindPeople => '演职员';

  @override
  String get searchHint => '搜索电影、剧集、演员';

  @override
  String get searchPrompt => '输入片名或人名开始搜索';

  @override
  String searchEmpty(String term) {
    return '没有找到“$term”';
  }

  @override
  String get favoritesEmpty => '还没有收藏。在详情页点心形按钮即可收藏。';

  @override
  String get loginTitle => '添加 Emby 服务器';

  @override
  String get loginSubtitle => '连接你的媒体库';

  @override
  String get loginServerUrl => '服务器地址';

  @override
  String get loginUsername => '用户名';

  @override
  String get loginPassword => '密码';

  @override
  String get loginAction => '登录';

  @override
  String get loginFailed => '登录失败';

  @override
  String get loginWrongCredentials => '用户名或密码不对。';

  @override
  String get loginCertificate =>
      '服务器的证书不受信任。如果这是你自己的服务器（比如用了自签名证书），可以忽略证书错误后登录。';

  @override
  String get loginIgnoreCertificate => '忽略并登录';

  @override
  String get serverAdd => '添加服务器';

  @override
  String get serverRemove => '移除';

  @override
  String serverRemoveTitle(String name) {
    return '移除“$name”？';
  }

  @override
  String get serverRemoveBody => '会删除此账号在本机的登录信息、线路和观看历史。服务器上的观看记录不受影响。';

  @override
  String get serverCurrent => '当前使用';

  @override
  String get serverUse => '切换到此服务器';

  @override
  String get serverRoutes => '线路';

  @override
  String get routeManage => '管理线路';

  @override
  String routeAccount(String name, String username) {
    return '$name · $username（自动复用当前账号）';
  }

  @override
  String get routeReuse => '已自动复用当前账号，无需重填密码。';

  @override
  String get routeEdit => '编辑线路';

  @override
  String get routeSave => '保存线路';

  @override
  String get routeCurrent => '当前';

  @override
  String get routeProbe => '测速';

  @override
  String get routeUnreachable => '不可达';

  @override
  String get routeIgnoreCert => '忽略证书';

  @override
  String get routeConflict => '线路已存在、账号或服务器不匹配，或线路列表已变更。请核对地址和账号后重试。';

  @override
  String get routeConfirmRemove => '确定删除这条线路？';

  @override
  String get routeAdd => '添加线路';

  @override
  String get routeRemove => '删除线路';

  @override
  String get routeName => '线路名称（可选）';

  @override
  String get routeNameHint => '例如：内网、反代';

  @override
  String get routeCheckFailed => '这条线路用不了';

  @override
  String get sectionMediaInfo => '媒体信息';

  @override
  String get sectionCast => '演职员';

  @override
  String get sectionSimilar => '相似影片';

  @override
  String get favoriteAdd => '收藏';

  @override
  String get favoriteRemove => '取消收藏';

  @override
  String get markPlayed => '标记为已看';

  @override
  String get markUnplayed => '标记为未看';

  @override
  String get mediaFile => '文件';

  @override
  String get mediaVideo => '视频';

  @override
  String get mediaAudio => '音频';

  @override
  String get mediaSubtitles => '字幕';

  @override
  String durationHm(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String durationM(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get playFromStart => '从头播放';

  @override
  String get playerPause => '暂停';

  @override
  String get playerPinWindow => '置顶播放窗口';

  @override
  String get playerUnpinWindow => '取消窗口置顶';

  @override
  String get playerPreviousEpisode => '上一集';

  @override
  String get playerNextEpisode => '下一集';

  @override
  String get playerMute => '静音';

  @override
  String get playerUnmute => '取消静音';

  @override
  String playerVolume(int value) {
    return '音量 $value';
  }

  @override
  String get playerVolumeBoost => '增强';

  @override
  String get playerMore => '更多播放工具';

  @override
  String get playerSettings => '设置';

  @override
  String get playerStats => '统计信息';

  @override
  String get playerEpisodes => '选集';

  @override
  String get playerEpisodesFull => '完整信息';

  @override
  String get playerEpisodesNumber => '仅集数';

  @override
  String get playerPrimarySubtitle => '主字幕';

  @override
  String get playerSubtitleOff => '关闭';

  @override
  String get playerSecondSubtitle => '次字幕';

  @override
  String get playerChapters => '章节';

  @override
  String get playerVersion => '版本';

  @override
  String get playerSpeed => '倍速';

  @override
  String get playerSoftwareDecoding => '软件解码';

  @override
  String playerNow(String decoder) {
    return '当前 $decoder';
  }

  @override
  String get playerScreenshot => '截图';

  @override
  String playerScreenshotSaved(String path) {
    return '截图已保存到 $path';
  }

  @override
  String get playerScreenshotFailed => '截图失败。请在设置里检查截图保存目录。';

  @override
  String get playerFullscreen => '全屏';

  @override
  String get playerExitFullscreen => '退出全屏';

  @override
  String playerReconnecting(int attempt, int total) {
    return '正在重新连接（$attempt/$total）';
  }

  @override
  String get playerSlow => '加载有点慢，可以在下方播放栏切换线路。';

  @override
  String playerNextIn(int seconds) {
    return '$seconds 秒后播放下一集';
  }

  @override
  String get playerPlayNow => '立即播放';

  @override
  String get settingsScreenshots => '截图';

  @override
  String get settingsScreenshotDir => '保存目录';

  @override
  String get settingsScreenshotFormat => '格式';

  @override
  String get settingsScreenshotSubtitles => '截图包含字幕';

  @override
  String get close => '关闭';

  @override
  String get playerSkipIntro => '跳过片头';

  @override
  String get playerSkipCredits => '跳过片尾';

  @override
  String get playerRoute => '线路';

  @override
  String get onlineSubTitle => '在线搜索字幕';

  @override
  String get onlineSubNeedsKey => '请先在“设置 > 字幕”中填写这个来源的密钥。';

  @override
  String get onlineSubFailed => '请求失败。请检查网络和密钥后重试。';

  @override
  String get onlineSubNone => '没有找到字幕。换个关键词试试。';

  @override
  String get onlineSubEmpty => '这个结果里没有可用的字幕文件。';

  @override
  String onlineSubArchive(String format) {
    return '不支持 $format 压缩包。请选择其他结果。';
  }

  @override
  String get onlineSubPickFile => '选择要加载的字幕文件';

  @override
  String onlineSubDownloads(int count) {
    return '下载 $count 次';
  }

  @override
  String get subStyleTitle => '字幕样式';

  @override
  String get subStyleAssNote => 'ASS 和 SSA 字幕自带样式。可在“设置 > 字幕”中选择要覆盖的样式。';

  @override
  String get subStyleDelay => '字幕延迟';

  @override
  String get subStyleFontSize => '字号';

  @override
  String get subStyleScale => '缩放';

  @override
  String get subStylePosition => '位置';

  @override
  String get subStyleSecondPosition => '次字幕位置';

  @override
  String get subStyleFont => '字体';

  @override
  String get subStyleFontHint => '字体名称，留空用默认字体';

  @override
  String get subStyleBold => '粗体';

  @override
  String get subStyleColor => '文字颜色';

  @override
  String get subStyleBorder => '描边粗细';

  @override
  String get subStyleBorderColor => '描边颜色';

  @override
  String get subStyleShadow => '阴影';

  @override
  String get subStyleShadowColor => '阴影颜色';

  @override
  String get danmaku => '弹幕';

  @override
  String get danmakuShow => '显示弹幕';

  @override
  String get danmakuOff => '弹幕已关闭。';

  @override
  String get danmakuNeedsCredentials =>
      '请先在“设置 > 弹幕”填写弹弹play 的 AppId 和 AppSecret。';

  @override
  String get danmakuLoading => '正在加载弹幕…';

  @override
  String danmakuLoaded(String title, int count) {
    return '$title · $count 条弹幕';
  }

  @override
  String get danmakuNotFound => '没有找到匹配的番剧或集数。';

  @override
  String get danmakuFailed => '加载弹幕失败。请检查网络和密钥。';

  @override
  String get danmakuChangeMatch => '更换匹配的番剧';

  @override
  String get danmakuOpacity => '不透明度';

  @override
  String get danmakuSize => '字号';

  @override
  String get danmakuSpeed => '滚动速度';

  @override
  String get danmakuArea => '显示区域';

  @override
  String get danmakuMax => '同屏数量上限';

  @override
  String get danmakuOffset => '时间偏移';

  @override
  String get danmakuOutline => '描边';

  @override
  String get danmakuBlock => '屏蔽';

  @override
  String get danmakuBlockScroll => '滚动弹幕';

  @override
  String get danmakuBlockTop => '顶部弹幕';

  @override
  String get danmakuBlockBottom => '底部弹幕';

  @override
  String get danmakuBlockColored => '彩色弹幕';

  @override
  String get danmakuKeywords => '屏蔽关键词';

  @override
  String get danmakuKeywordsHint => '用逗号或换行分隔，正则表达式写成 /内容/';

  @override
  String get settingsPlayback => '播放配置';

  @override
  String get settingsAudioDevice => '音频输出设备';

  @override
  String get settingsAudioDeviceAuto => '自动';

  @override
  String get settingsPassthrough => '音频直通';

  @override
  String get settingsPassthroughHint =>
      '把 AC3、E-AC3、DTS、DTS-HD、TrueHD 原样送给功放解码。没有功放或回音壁时不要开启。';

  @override
  String get settingsExclusive => '独占模式';

  @override
  String get settingsExclusiveHint => '播放时独占音频设备，其他程序没有声音。';

  @override
  String get settingsFonts => '字幕字体';

  @override
  String settingsFontsHint(int count) {
    return '把 .ttf、.otf、.ttc 字体文件放进这个文件夹，下次播放时生效。现有 $count 个文件。';
  }

  @override
  String get settingsOpenFolder => '打开文件夹';

  @override
  String get settingsMpvConf => '自定义播放选项（mpv.conf）';

  @override
  String get settingsMpvConfHint => '每行填写一项，格式为“名称=值”。自定义选项会优先于上方设置，下次播放时生效。';

  @override
  String settingsMpvConfIgnored(String names) {
    return '以下选项不受支持或由播放器管理，已忽略：$names';
  }

  @override
  String get settingsOnlineSub => '在线字幕源';

  @override
  String get settingsOpenSubtitlesKey => 'OpenSubtitles API Key';

  @override
  String get settingsAssrtToken => 'ASSRT Token';

  @override
  String get settingsDandanAppId => '弹弹play AppId';

  @override
  String get settingsDandanAppSecret => '弹弹play AppSecret';

  @override
  String get settingsSecretsHint => 'Windows 会单独加密保存这些密钥。';

  @override
  String get subStyleReset => '恢复默认样式';

  @override
  String get trayShow => '显示主窗口';

  @override
  String get trayQuit => '退出';

  @override
  String get closeAskTitle => '关闭窗口时要做什么？';

  @override
  String get closeAskBody =>
      '最小化到托盘后，Seal Player 留在后台，点托盘图标可以回来。以后可以在 设置 > 常规 里更改。';

  @override
  String get closeToTray => '最小化到托盘';

  @override
  String get closeExit => '退出程序';

  @override
  String get closeActionAsk => '每次询问';

  @override
  String get settingsCloseAction => '关闭窗口时';

  @override
  String get settingsCloseActionHint =>
      '最小化到托盘时，正在播放的视频会先停止并保存进度。托盘图标只在选择“最小化到托盘”后显示。';

  @override
  String get liveNow => '直播';

  @override
  String get livePreviousChannel => '上一个频道';

  @override
  String get liveNextChannel => '下一个频道';

  @override
  String get liveChannels => '频道';

  @override
  String get liveEmpty => '这台服务器上没有直播频道。';

  @override
  String get settingsLive => '直播';

  @override
  String get settingsLiveDirect => '直播使用直链';

  @override
  String get settingsLiveDirectHint =>
      '频道有自己的直播地址（IPTV 源）时，播放器直接连接这个地址，不经过 Emby 服务器。频道放不出来时请关闭。';

  @override
  String get settingsGeneral => '常规';

  @override
  String get settingsGroupApplication => '通用';

  @override
  String get settingsGroupPlayback => '播放器';

  @override
  String get settingsNetwork => '网络';

  @override
  String get settingsTrakt => 'Trakt';

  @override
  String get settingsBackup => '备份与还原';

  @override
  String get settingsAbout => '关于';

  @override
  String get settingsAudio => '音频';

  @override
  String get settingsBrowse => '浏览…';

  @override
  String get settingsProxy => '代理';

  @override
  String get proxyDirect => '不使用代理';

  @override
  String get proxySystem => '使用系统代理';

  @override
  String get proxyManual => '手动设置';

  @override
  String get proxySystemNone => 'Windows 里现在没有开启代理，应用会直接连接。';

  @override
  String proxySystemFound(String server) {
    return 'Windows 当前的代理：$server';
  }

  @override
  String get proxyAddress => '代理地址';

  @override
  String get proxyAddressInvalid => '地址格式不对。请写成 主机:端口，例如 127.0.0.1:7890。';

  @override
  String get proxyEmby => 'Emby 服务器';

  @override
  String get proxyEmbyHint => '包括接口、图片和视频流。';

  @override
  String get proxyOthers => '第三方服务';

  @override
  String get proxyOthersHint =>
      'Trakt、Simkl、WeTrakr、OpenSubtitles、ASSRT、弹弹play 和 WebDAV。';

  @override
  String get proxyHint => '只支持 HTTP 代理，不支持 SOCKS。改动对之后的请求和下一次播放生效。';

  @override
  String get settingsCertificates => '证书';

  @override
  String get certificatesIgnore => '忽略此服务器的证书错误';

  @override
  String get serverProxyPrivate => '内网地址也使用所选出口（本机回环除外）';

  @override
  String get certificatesHint => '只在服务器使用自签名证书时开启。';

  @override
  String get certificatesConfirmTitle => '忽略证书错误？';

  @override
  String get certificatesConfirmBody =>
      '开启后，此服务器的各条线路将不再验证证书。别人可能冒充它并截获你的登录信息。其他服务器不受影响。';

  @override
  String get certificatesConfirm => '仍然开启';

  @override
  String get traktHint => '播放达到设定进度或手动标记已看时同步。关闭同步后会保留登录状态。';

  @override
  String traktSignIn(String service) {
    return '登录 $service';
  }

  @override
  String get traktSignOut => '退出登录';

  @override
  String traktSignedIn(String service) {
    return '已登录 $service';
  }

  @override
  String traktSignedInAs(String name) {
    return '已登录：$name';
  }

  @override
  String traktPending(int count) {
    return '$count 条观看记录等待同步';
  }

  @override
  String get traktSyncNow => '立即同步';

  @override
  String get traktBrowserSignIn => '用浏览器登录';

  @override
  String get traktDeviceSignIn => '使用设备码';

  @override
  String get traktBrowserSteps => '请在浏览器中完成登录，然后回到这个窗口。';

  @override
  String get traktSignInUnavailable => '无法在浏览器中登录，请试试设备码。';

  @override
  String get traktRequesting => '正在获取验证码…';

  @override
  String get traktSteps => '在浏览器中打开下方网址，登录后输入验证码。';

  @override
  String get traktOpenPage => '打开网页';

  @override
  String get traktCopyCode => '复制验证码';

  @override
  String get traktWaiting => '等待你在网页上确认…';

  @override
  String get traktDenied => '授权被拒绝，或这个验证码已失效。请重试。';

  @override
  String get traktExpired => '验证码已过期。请重试。';

  @override
  String get traktBrowserTimeout => '登录超时，请重试。';

  @override
  String get traktFailed => '登录失败，请检查网络连接后重试。';

  @override
  String get backupHint => '备份包含所有服务器（含私密服务器）、登录信息、应用设置和服务密钥，不包含本机观看历史。';

  @override
  String get backupPassword => '备份密码（选填）';

  @override
  String get backupPasswordHint =>
      '设置密码后，备份会加密。还原时请在这里输入相同的密码。留空会让拿到备份的人看到登录信息和密钥。';

  @override
  String get backupLocal => '本地文件';

  @override
  String get backupSave => '备份到文件…';

  @override
  String get backupRestoreFile => '从文件还原…';

  @override
  String backupSaved(String path) {
    return '已备份到 $path';
  }

  @override
  String get backupUploaded => '已上传到 WebDAV。';

  @override
  String webdavHint(String file) {
    return '备份保存为这个文件夹里的 $file，每次上传覆盖上一次的备份。';
  }

  @override
  String get webdavUrl => '文件夹地址';

  @override
  String get webdavUser => '用户名';

  @override
  String get webdavPassword => '密码';

  @override
  String get webdavInsecure =>
      '这个地址没有加密（http）。WebDAV 密码和备份内容会以明文传输。建议改用 https，或者给备份设置密码。';

  @override
  String get webdavUpload => '上传备份';

  @override
  String get webdavRestore => '从 WebDAV 还原';

  @override
  String get restoreConfirmTitle => '还原这个备份？';

  @override
  String restoreConfirmTime(String time) {
    return '备份时间：$time';
  }

  @override
  String get restoreConfirmBody => '还原会覆盖现有的服务器、设置和密钥，并删除被移除账号的本机观看历史。完成后回到首页。';

  @override
  String get restoreAction => '还原';

  @override
  String get backupErrorPasswordNeeded => '这个备份设了密码。请先填写备份密码，再还原一次。';

  @override
  String get backupErrorWrongPassword => '备份密码不对。请重新填写后再试。';

  @override
  String get backupErrorInvalid => '这不是 Seal Player 的备份文件，或者文件已损坏。';

  @override
  String get backupErrorNewer => '这个备份来自更新版本的 Seal Player。请先升级应用再还原。';

  @override
  String get backupErrorFile => '无法读写这个文件。请换一个位置再试。';

  @override
  String get backupErrorOther => '操作失败。详细原因见日志（设置 > 关于）。';

  @override
  String get webdavErrorAddress => 'WebDAV 地址不对。请写成 https://主机/文件夹。';

  @override
  String get webdavErrorAuth => 'WebDAV 拒绝了访问。请检查用户名和密码。';

  @override
  String get webdavErrorMissing => 'WebDAV 上没有找到备份文件。请先上传一次备份，或检查文件夹地址。';

  @override
  String webdavErrorStatus(int code) {
    return 'WebDAV 返回了错误（$code）。请检查文件夹地址。';
  }

  @override
  String get webdavErrorUnreachable => '连不上 WebDAV 服务器。请检查地址和网络。';

  @override
  String aboutVersion(String version) {
    return '主程序版本：$version';
  }

  @override
  String aboutPlayer(String version) {
    return '播放器核心 MPV 版本：$version';
  }

  @override
  String aboutRevision(String revision) {
    return '（$revision）';
  }

  @override
  String get aboutProject => '在 GitHub 上查看 Seal Player';

  @override
  String get aboutUpdates => '版本更新';

  @override
  String get aboutStoreUpdates => '更新由 Microsoft Store 管理';

  @override
  String get aboutOpenStore => '打开 Microsoft Store';

  @override
  String get aboutStoreFailed => '无法打开 Microsoft Store。请从开始菜单打开商店并检查更新。';

  @override
  String get aboutCheck => '检查更新';

  @override
  String get aboutCheckingButton => '正在检查…';

  @override
  String get aboutChecking => '正在检查更新…';

  @override
  String get aboutLatest => '当前已是最新版本';

  @override
  String aboutAvailable(String version, String page) {
    return '检测到新版本 $version（$page）';
  }

  @override
  String get aboutReleasePage => '发布页面';

  @override
  String get updateNow => '立即更新';

  @override
  String get updateLater => '暂不更新';

  @override
  String get updateAvailableHint => '更新后会保留你的服务器、设置和观看记录。';

  @override
  String get updateUnknownInstall => '无法确认安装方式，请前往发布页面手动更新。';

  @override
  String get updateNoAsset => '未找到可验证的更新文件，请前往发布页面手动更新。';

  @override
  String updateDownload(String version) {
    return '正在下载 $version';
  }

  @override
  String updateDownloaded(String version) {
    return '$version 已下载';
  }

  @override
  String get updateSaved => '随时可以继续更新，下次启动时也会保留。';

  @override
  String get updateProxy => '下载跟随播放器的网络与代理设置。';

  @override
  String get updateVerifying => '正在校验更新文件…';

  @override
  String get updateInstalling => '正在准备更新…';

  @override
  String get updateFailed => '下载未完成，请检查网络后重试。';

  @override
  String get updateCancelled => '已取消下载。';

  @override
  String get updateStorage => '无法保存更新文件，请检查磁盘空间和写入权限后重试。';

  @override
  String get updateNetworkChanged => '网络或代理设置已更改，请重新下载。';

  @override
  String get updateInvalid => '更新文件校验失败，请重新下载。';

  @override
  String get updateLaunchFailed => '未能打开安装程序，请重试或前往发布页面手动更新。';

  @override
  String get updateBlocked => '无法安全替换程序文件，请检查目录权限、文件占用和磁盘空间，或前往发布页面手动更新。';

  @override
  String get updateReady => '新版本已下载';

  @override
  String get updateInstalled => '安装版';

  @override
  String get updatePortable => '便携版';

  @override
  String updateSetupPrompt(String version) {
    return 'Seal Player $version 已准备好。现在关闭播放器并打开安装程序吗？';
  }

  @override
  String get updateSetupDetail => '安装程序会保留你的服务器、设置和观看记录。安装完成后，你可以从安装程序重新打开播放器。';

  @override
  String updatePortablePrompt(String version) {
    return 'Seal Player $version 已准备好。现在关闭播放器并替换程序文件吗？';
  }

  @override
  String get updatePortableDetail =>
      '更新助手会替换程序文件并重新打开播放器。你的服务器、设置和观看记录都会保留在原处。';

  @override
  String get updatePortableWarning => '替换失败时会保留旧版本。更新期间请不要关闭电脑。';

  @override
  String get updateActivePlayback => '更新会停止当前播放并保存进度。';

  @override
  String get updateActiveDownloads => '更新会暂停离线下载，之后可手动继续。';

  @override
  String get updateActiveRoom => '更新会退出当前的一起看房间。';

  @override
  String get updateBusy => '还有任务正在处理，请稍后重试。';

  @override
  String get updateEstimating => '正在估算剩余时间…';

  @override
  String get aboutCheckUnknown => '暂时无法确认是否有新版本';

  @override
  String get aboutCheckFailed => '检查更新失败，请检查网络后重试。';

  @override
  String get aboutChanges => '更新日志';

  @override
  String get aboutChangesLoading => '正在加载更新说明…';

  @override
  String get aboutChangesEmpty => '这个版本没有发布更新说明。';

  @override
  String get aboutChangesFailed => '暂时无法加载更新说明，请稍后重试。';

  @override
  String get aboutVisitReleases => '前往更新发布页面';

  @override
  String get settingsLogs => '日志';

  @override
  String get settingsLogsHint => '日志已隐藏登录信息和密码。反馈问题时请附上最新的日志文件。';

  @override
  String get settingsCache => '缓存';

  @override
  String get settingsClearCache => '清空缓存';

  @override
  String get settingsLicenses => '许可证';

  @override
  String get settingsLicensesHint =>
      'Seal Player 是以 GNU GPLv3 发布的自由软件（GPL-3.0-only，不含“或更高版本”）。使用小米 MiSans 字体、mpv、FFmpeg 和 Vulkan Loader；许可全文与源码地址见许可列表。';

  @override
  String get settingsViewLicenses => '许可证与源码';

  @override
  String settingsLicensesFlutter(int count) {
    return 'Flutter 与依赖包的许可证（$count）';
  }

  @override
  String get traktNeedsClientId => '此版本暂时无法登录 Trakt。';

  @override
  String get roomPlaybackFailed => '暂时无法播放这部影片，请重试或切换线路。';

  @override
  String get watchTogether => '一起看';

  @override
  String get beaconLinkRoom => '已连接房间';

  @override
  String get beaconLinkReady => '已连接服务器，尚未加入房间';

  @override
  String get beaconLinkDown => '未连接或连接已断开';

  @override
  String get roomVersionMissing => '找不到房间里选的版本，请从下方选择其他版本。';

  @override
  String versionNumber(Object number) {
    return '版本 $number';
  }

  @override
  String get roomConfirmSite => '请确认登录网站';

  @override
  String get roomSite => '一起看网站';

  @override
  String get roomSignInHere => '你将在这里登录';

  @override
  String get roomGrantAccess => '登录后允许播放器访问';

  @override
  String get roomContinueBrowser => '在浏览器中继续';

  @override
  String get roomSwitchSite => '切换一起看网站';

  @override
  String roomSwitchSitePrompt(Object currentSite, Object site, Object code) {
    return '要退出 $currentSite，改到以下网站登录吗？\n\n$site\n房间码 $code';
  }

  @override
  String get roomSwitchConfirm => '退出并切换';

  @override
  String get roomSiteAddress => '同步服务器地址';

  @override
  String get roomAppId => '应用编号（App ID）';

  @override
  String get roomAccountService => '账号与服务';

  @override
  String get roomServiceHint => '更改服务器或应用编号后，下次登录时生效。';

  @override
  String get roomSignOutHint => '请先在「一起看」面板离开房间，再退出登录。';

  @override
  String get roomChangeServer => '更改服务器';

  @override
  String get roomRestoreDefaults => '恢复默认';

  @override
  String get roomSyncSettings => '同步策略';

  @override
  String roomTolerance(int seconds) {
    return '允许偏差 · $seconds 秒';
  }

  @override
  String get roomToleranceHint => '与主播放器相差在这个范围内时，不会开始调速或跳转。';

  @override
  String get roomSyncSmooth => '平滑倍速追赶（推荐）';

  @override
  String get roomSyncSmoothHint => '落后时稍微加速，领先时稍微放慢，差得太远时直接跳转。';

  @override
  String get roomSyncJump => '直接跳转对齐';

  @override
  String get roomSyncJumpHint => '超出允许偏差时，直接跳到主播放器的进度。';

  @override
  String get roomSyncPlayPause => '仅同步播放与暂停';

  @override
  String get roomSyncPlayPauseHint => '跟随主播放器换片、播放和暂停。想跟上进度时，在「一起看」面板点「对齐进度」。';

  @override
  String get roomAlign => '对齐进度';

  @override
  String get roomBrowserLogin => '在浏览器中登录';

  @override
  String get roomBufferPolicy => '有人卡顿时怎么办';

  @override
  String get roomSeparate => '各自缓冲';

  @override
  String get roomWaitAll => '等待所有人';

  @override
  String get roomHostDecides => '房主决定';

  @override
  String get roomPassword => '房间密码（可选）';

  @override
  String get roomCreate => '创建 Emby 房间并播放';

  @override
  String get roomInvitationHint => '房间码或邀请链接';

  @override
  String get roomInvite => '邀请';

  @override
  String get roomSingleInvite => '一次性邀请';

  @override
  String get roomJoin => '加入房间';

  @override
  String get roomSwitchInvite => '切换到邀请中的网站';

  @override
  String roomWaitApproval(Object number) {
    return '正在等房主同意。申请号 $number，可发给房主核对。';
  }

  @override
  String get roomExportTitle => '导出连接诊断';

  @override
  String get roomSaveFile => '保存诊断文件';

  @override
  String get roomPending => '等待测量';

  @override
  String get roomDiagnostics => '连接诊断';

  @override
  String roomConnection(Object transport) {
    return '连接状态：$transport';
  }

  @override
  String get roomHttpOnly => '只用备用连接';

  @override
  String roomReconnects(Object reconnects, Object downgrades) {
    return '重新连接 $reconnects 次 · 切换备用连接 $downgrades 次';
  }

  @override
  String roomRetries(Object upgradeFailures, Object retries) {
    return '切回主连接失败 $upgradeFailures 次 · 重新发送 $retries 次';
  }

  @override
  String roomTiming(Object clockSamples, Object time) {
    return '已核对时间 $clockSamples / 3 次 · 最短响应时间 $time';
  }

  @override
  String roomDelay(Object delay) {
    return '上次同步延迟 $delay';
  }

  @override
  String roomEvents(Object applied, Object corrections) {
    return '已同步 $applied 次 · 调整进度 $corrections 次';
  }

  @override
  String get roomExport => '导出诊断';

  @override
  String get roomSaved => '已保存诊断文件';

  @override
  String get roomCopy => '复制房间码';

  @override
  String get roomReconnect => '连接断开了，正在重新连接…';

  @override
  String get roomRetryNow => '立即重试';

  @override
  String get roomChooseLead => '请选择主播放器，大家会跟着它的进度看。';

  @override
  String get roomWaitLead => '正在等房主选择主播放器。';

  @override
  String get roomLeadOffline => '主播放器已离线。可以等它回来，也可以请房主换一台。';

  @override
  String get roomLeading => '这台设备是主播放器，大家会跟着你的进度看。';

  @override
  String get roomWaitSync => '正在等主播放器同步进度…';

  @override
  String get roomFollowing => '正在跟随主播放器。';

  @override
  String get roomFallback => '已切换到备用连接，仍可一起看。网络恢复后会自动切回。';

  @override
  String get roomRenew => '登录即将过期，点此重新登录';

  @override
  String get roomShareHint => '播放一部影片，再从播放器顶部的「一起看」面板分享给大家。';

  @override
  String get roomWaitVideo => '正在等大家选片。';

  @override
  String roomSharePlay(Object title) {
    return '分享并播放 $title';
  }

  @override
  String roomAcceptSeek(Object position) {
    return '接受跳转至 $position';
  }

  @override
  String get roomAcceptPause => '接受暂停请求';

  @override
  String get roomAcceptPlay => '接受播放请求';

  @override
  String roomWaitBuffer(int buffering) {
    return '有 $buffering 台设备还在缓冲，等大家准备好再继续。';
  }

  @override
  String roomHostBuffer(int buffering) {
    return '$buffering 台设备正在缓冲，由房主决定是否暂停。';
  }

  @override
  String roomContinueBuffer(int buffering) {
    return '有 $buffering 台设备正在缓冲，其他人可以继续看。';
  }

  @override
  String get roomHold => '保持暂停';

  @override
  String get roomLeave => '离开房间';

  @override
  String get roomCloseConfirm => '确认解散所有人的房间';

  @override
  String get roomClose => '解散房间';

  @override
  String get roomMissingAccount => '没有匹配的账号。请在服务器设置中登录房主使用的 Emby 服务器。';

  @override
  String get roomChooseAccount => '已选好 Emby 影片，请选择播放账号。';

  @override
  String get roomAccount => 'Emby 账号';

  @override
  String get roomRoute => '当前线路';

  @override
  String get roomMatch => '匹配并播放';

  @override
  String get roomSyncPlay => '同步播放';

  @override
  String get roomOtherVersions => '其他版本';

  @override
  String get roomOnlinePlay => '在线播放';

  @override
  String get roomDownloadDiffers => '下载的版本或时长与房间不一致，画面可能不同步。请确认后选择。';

  @override
  String get roomDownloadMissing => '本地文件缺失或无法读取，请重新下载或选择在线播放。';

  @override
  String get roomDownloadIdentity => '暂时无法确认下载的版本，请连接原 Emby 服务器后重试。仍可单独离线播放。';

  @override
  String get roomDownloadHidden => '一起看无法访问这份下载。请确认原账号可见，再试一次。';

  @override
  String get roomThisDevice => '本机';

  @override
  String get roomWeb => '网页';

  @override
  String get roomPlayer => '播放器';

  @override
  String get roomOffline => '离线';

  @override
  String get roomLoading => '载入中';

  @override
  String get roomReady => '就绪';

  @override
  String get roomNoVideo => '还没找到片源';

  @override
  String roomBufferSeconds(int seconds) {
    return '已缓冲 $seconds 秒';
  }

  @override
  String get roomOnline => '在线';

  @override
  String get roomLead => '主播放器';

  @override
  String get roomMakeLead => '设为主播放器';

  @override
  String get roomErrorInvalidAddress =>
      '请填写一起看网站的首页地址，例如 https://beacon.example.com。';

  @override
  String get roomErrorWebOnly => '这个网站只支持网页登录，请联系管理员开通播放器登录。';

  @override
  String get roomErrorNativeId => '请在设置的「一起看」中核对服务器地址和应用编号。';

  @override
  String get roomErrorLoginChanged => '网站的登录方式有变，请离开房间后重新登录。';

  @override
  String get roomErrorInvalidIssuer => '登录网站和之前确认的不一致。请核对网址，或联系网站管理员。';

  @override
  String get roomErrorPortBusy => '播放器暂时无法接收登录结果。请关闭其他登录窗口，稍后再试。';

  @override
  String get roomErrorTimeout => '登录还没完成，请重试并在浏览器中确认登录。';

  @override
  String get roomErrorInvalidAccess => '登录已过期，请重新登录。';

  @override
  String get roomErrorLeaveFirst => '请先离开当前房间。';

  @override
  String get roomErrorAccountRestricted => '这个账号暂时无法使用一起看，请联系网站管理员。';

  @override
  String get roomErrorApiScope => '这个账号还不能在播放器里使用一起看。请联系网站管理员开通后重新登录。';

  @override
  String get roomErrorInvalidSession => '这台设备已离开房间。若房间仍在，请重新加入。';

  @override
  String get roomErrorInvalidCode => '请输入八位房间码或邀请链接。';

  @override
  String get roomErrorDifferentInstance => '邀请来自另一个网站，请切换到邀请中的网站后再加入。';

  @override
  String get roomErrorInvalidPassword => '这个房间需要密码，请向房主确认后再输入。';

  @override
  String get roomErrorInvalidInvite => '一次性邀请无效或已过期，请向房主索取新链接。';

  @override
  String get roomErrorUnavailable => '暂时无法连接一起看服务，请检查网络后重试。';

  @override
  String get roomErrorDeniedJoin => '这次申请没有通过，请联系房主。';

  @override
  String get roomErrorRetryApproval => '刚才断开了连接，正在重新查看审批结果。';

  @override
  String get roomErrorRequestClosed => '申请已失效，请重新加入。';

  @override
  String get roomErrorExport => '保存诊断文件失败，请重试。';

  @override
  String get roomErrorLocked => '房间已锁定，请联系房主解锁。';

  @override
  String get roomErrorRoomFull => '房间人数或设备已满，请稍后再加入。';

  @override
  String get roomErrorNotFound => '找不到房间或入房申请，请核对房间码后重新加入。';

  @override
  String get roomErrorForbidden => '你没有这项权限，请联系房主。';

  @override
  String get roomErrorOwnerRequired => '请先转让房主或解散房间。';

  @override
  String get roomErrorMissingServer => '暂时无法确认是哪台 Emby 服务器，请检查所选账号和线路。';

  @override
  String get roomErrorWrongServer => '请回到房间，选择同一台 Emby 服务器上的账号。';

  @override
  String get roomErrorNoMedia => '这个账号无法播放这部影片。请换用同一台服务器上的其他账号，或请房主换片。';

  @override
  String get roomErrorUnsupportedRoom =>
      '播放器暂时只能一起看 Emby 影片。请加入选片方式为「同一 Emby 服务器」的房间。';

  @override
  String get roomErrorUnsupported => '这个网站暂时无法连接播放器，请核对网址或联系网站管理员。';

  @override
  String get roomErrorStorage => '无法在这台设备上保存登录信息，请稍后重试。';

  @override
  String get roomErrorRateLimited => '操作过于频繁，请稍后重试。';

  @override
  String get roomErrorStaleSource => '房间已更新，请重新选择。';

  @override
  String get roomErrorFailed => '这次操作没能完成，请稍后再试。';

  @override
  String get playSeparator => '：';

  @override
  String get detailCached => '未能更新详情，仍显示已有资料。';

  @override
  String get detailSourceFailed => '未能载入片源信息。';

  @override
  String get trackSelected => '当前选择';

  @override
  String get trackType => '类型';

  @override
  String get trackIndex => '索引';

  @override
  String get trackDisplayTitle => '显示标题';

  @override
  String get trackDisplayLanguage => '显示语言';

  @override
  String get trackCodec => '编码器';

  @override
  String get trackBitrate => '码率';

  @override
  String get trackDynamicRange => '动态范围';

  @override
  String get trackBitDepth => '位深度';

  @override
  String get trackPixelFormat => '像素格式';

  @override
  String get trackWidth => '宽度';

  @override
  String get trackHeight => '高度';

  @override
  String get trackAspectRatio => '长宽比';

  @override
  String get trackFrameRate => '帧率';

  @override
  String get trackProfile => '配置';

  @override
  String get trackVideoType => '视频类型';

  @override
  String get trackColorSpace => '色彩空间';

  @override
  String get trackTransfer => '传递特性';

  @override
  String get trackPrimaries => '原色';

  @override
  String get trackChannels => '声道数';

  @override
  String get defaultLabel => '默认';

  @override
  String get trackExternal => '外部';

  @override
  String get trackForced => '强制';

  @override
  String get removeContinueFailed => '移除失败';

  @override
  String get removeContinue => '从继续观看中移除';

  @override
  String get removedContinue => '已从继续观看中移除';

  @override
  String get directLink => '播放直链';

  @override
  String get directLinkHint => '可在外部播放器中打开这个版本。默认只显示地址来源。';

  @override
  String get copied => '已复制';

  @override
  String get copy => '复制';

  @override
  String get directLinkWarning => '拿到链接的人可以直接播放，无需登录。服务器地址或登录信息变更后，链接可能失效。';

  @override
  String get hide => '隐藏';

  @override
  String get show => '显示';

  @override
  String chapterNumber(Object number) {
    return '章节 $number';
  }

  @override
  String get director => '导演';

  @override
  String get writer => '编剧';

  @override
  String get producer => '制片';

  @override
  String get castCrew => '演职员';

  @override
  String get studios => '工作室';

  @override
  String get linkFailed => '无法打开链接';

  @override
  String get externalLinks => '外部链接';

  @override
  String episodeMissing(Object number) {
    return '找不到第 $number 集。';
  }

  @override
  String get ok => '确定';

  @override
  String seasonCount(int count) {
    return '季 ($count)';
  }

  @override
  String get seasonsEmpty => '这部剧还没有季。';

  @override
  String get seasonEmpty => '这一季还没有剧集。';

  @override
  String get backToSeasons => '返回季列表';

  @override
  String get jumpToEpisode => '跳转到集数';

  @override
  String episodeCount(int count) {
    return '$count 集';
  }

  @override
  String get moreFromSeason => '本季其他剧集';

  @override
  String get episodeNumber => '集数';

  @override
  String get jump => '跳转';

  @override
  String get showPrivateServers => '显示私密服务器';

  @override
  String get libraryStats => '媒体库统计';

  @override
  String get libraryStatsFailed => '部分统计获取失败，请刷新重试。';

  @override
  String get statsRefresh => '刷新';

  @override
  String get statsSingleVersion => '不含多个版本';

  @override
  String get statsMultiVersion => '含多个版本';

  @override
  String get serverCertificateWarning =>
      '仅此 HTTPS 线路将跳过证书验证。其他人可能冒充服务器并截获登录信息。';

  @override
  String get serverUsernameRequired => '请输入用户名。';

  @override
  String get serverTestError => '登录测试失败，请检查服务器地址和账号。';

  @override
  String get fieldRequired => '，必填';

  @override
  String get serverUseHttps => '使用 HTTPS';

  @override
  String get serverIgnoreCert => '忽略此线路的证书错误';

  @override
  String get serverKeepLogin => '留空保留当前登录';

  @override
  String get serverBlankPassword => '无密码账号可留空';

  @override
  String get serverVerifyRoute => '请验证一次当前账号。密码会加密保存在本机，后续新增线路无需重填。';

  @override
  String get serverConnectionStep => '连接信息';

  @override
  String get serverDetailsStep => '详细配置';

  @override
  String get serverSaveConnection => '保存连接信息';

  @override
  String get serverSaveConfig => '保存配置';

  @override
  String get serverPreviousStep => '返回上页';

  @override
  String get serverSkipCheck => '仍前往配置网络与备注';

  @override
  String get serverSettings => '服务器设置';

  @override
  String get serverServices => '配套设施';

  @override
  String get serverNetwork => '网络设置';

  @override
  String get serverNote => '备注';

  @override
  String get serverPrivate => '私密服务器';

  @override
  String get serverTest => '测试';

  @override
  String get serverTestOk => '测试成功';

  @override
  String get serverTestFailed => '测试失败';

  @override
  String get add => '添加';

  @override
  String get editServerNote => '修改备注';

  @override
  String get passwordRequired => '请输入当前密码和新密码。';

  @override
  String get passwordMismatch => '两次输入的新密码不一致。';

  @override
  String get passwordIncorrect => '当前密码错误或登录已失效，请核对后重试。';

  @override
  String get passwordRejected => '服务器拒绝修改，请检查当前密码和新密码要求。';

  @override
  String get passwordUnavailable => '此服务器不支持在线修改密码。';

  @override
  String get passwordChangeFailed => '密码修改失败。请检查连接后再试。';

  @override
  String get changePassword => '修改密码';

  @override
  String get passwordChanged => '服务器密码已修改。';

  @override
  String get currentPassword => '当前密码';

  @override
  String get newPassword => '新密码';

  @override
  String get repeatPassword => '确认新密码';

  @override
  String get serverRemovalIncomplete => '未能完整移除账号';

  @override
  String get noVisibleServers => '暂无可见服务器';

  @override
  String get manualSort => '手动排序';

  @override
  String get lastWatched => '上次观看';

  @override
  String get hideWatchedDate => '隐藏上次观看日期';

  @override
  String get makePrivate => '设为私密';

  @override
  String get watchHistory => '观看历史';

  @override
  String get playStrmDirect => 'STRM 直链播放';

  @override
  String get disablePreload => '禁用图片预加载';

  @override
  String get watchedToday => '今天看过';

  @override
  String get watchedYesterday => '昨天看过';

  @override
  String watchedDaysAgo(int days) {
    return '$days 天前看过';
  }

  @override
  String get historyCurrent => '没有更新的记录';

  @override
  String historyUpdated(int count) {
    return '已更新 $count 条记录';
  }

  @override
  String get historySyncFailed => '同步失败，已保留本机记录';

  @override
  String get historyClearConfirm => '清空此账号的本机观看历史？';

  @override
  String get historyDeleteConfirm => '删除这条本机记录？';

  @override
  String get historyDeleteHint => '只删除本机记录。下次手动同步时，Emby 上的记录会重新导入。';

  @override
  String get clear => '清空';

  @override
  String get delete => '删除';

  @override
  String get historyDeleteFailed => '删除失败，请重试';

  @override
  String get historyEmpty => '暂无本机观看记录';

  @override
  String get historyClear => '清空本机观看历史';

  @override
  String get historySync => '同步';

  @override
  String get historyDelete => '删除本机记录';

  @override
  String get netManageCore => '网络服务';

  @override
  String get netStopped => '未运行';

  @override
  String get netRunningSince => '运行中 · 启动时间';

  @override
  String get netRestart => '重启网络服务';

  @override
  String get netConfiguration => '网络配置';

  @override
  String get netIpv6Hint => '允许播放器连接 IPv6 地址。';

  @override
  String get netDns => '使用系统 DNS';

  @override
  String get netDnsHint => '使用 Windows 的设置查找网站地址。';

  @override
  String get netRestartHint => '更改这些设置会重新连接网络。';

  @override
  String get netLatencyTests => '延迟测试';

  @override
  String get netTestOptions => '测试地址与超时';

  @override
  String get netTestSettings => '测速设置';

  @override
  String get netConcurrent => '同时测速的节点数';

  @override
  String get netLogging => '日志';

  @override
  String get netLogLevel => '记录哪些日志';

  @override
  String get netLogLimit => '保留条数';

  @override
  String get netLogRetention => '退出播放器或重启网络服务后，日志会自动清空。';

  @override
  String get netGeoData => '地理数据';

  @override
  String get netGeoBundled => '使用内置数据';

  @override
  String get netUpdated => '上次更新';

  @override
  String get netUpdateNow => '立即更新';

  @override
  String get netGeoHint => '规则模式可直接使用内置数据。点击更新可从 MetaCubeX 下载新版，完成后会重新连接。';

  @override
  String get netResetTitle => '重置失效的分组选择？';

  @override
  String get netResetHint => '以下分组中原来选择的节点已失效。更新后会重新选择节点，连接线路可能会改变。';

  @override
  String get netResetUpdate => '重置并更新';

  @override
  String get netLocalProfile => '本地配置';

  @override
  String get netFeed => '订阅';

  @override
  String netFeedSummary(int count, int rules) {
    return '$count 个节点 · $rules 条规则';
  }

  @override
  String get listSeparator => '、';

  @override
  String netFeedInUse(Object uses) {
    return '$uses 正在使用此订阅，请先切换出口。';
  }

  @override
  String get netImport => '导入';

  @override
  String get netImportFile => '从本地文件导入';

  @override
  String get netRefreshAll => '全部更新';

  @override
  String get netDefaultInterval => '默认更新间隔';

  @override
  String get netLocal => '本地';

  @override
  String netNodeCount(int count) {
    return '$count 个节点';
  }

  @override
  String get netNodesOnly => '仅节点';

  @override
  String netSkipped(int count) {
    return '跳过 $count 个';
  }

  @override
  String get netDragHint => '拖动排序，或按 Alt + ↑ / ↓';

  @override
  String get netImportedAt => '导入于';

  @override
  String get netUpdatedAt => '更新于';

  @override
  String get netAutoRefresh => '自动更新';

  @override
  String get netManageNodes => '管理节点';

  @override
  String get netExpired => '已到期';

  @override
  String get netExpires => '到期';

  @override
  String get netImportLocal => '导入本地配置';

  @override
  String get netImportHint => '仅导入文件内容，不保存文件路径或自动更新。';

  @override
  String get netTraffic => '网络流量';

  @override
  String get netTrafficError => '暂时无法读取流量';

  @override
  String get netDownloaded => '累计下载';

  @override
  String get netUploaded => '累计上传';

  @override
  String get netMemory => '代理占用的内存';

  @override
  String get netDisconnectTitle => '断开全部连接？';

  @override
  String get netDisconnectWarning => '这会中断正在播放的视频和其他网络请求。';

  @override
  String get netDisconnectConfirm => '确认断开';

  @override
  String get netAllServices => '全部服务';

  @override
  String get netThirdParty => '第三方服务';

  @override
  String get netActiveConnections => '活动连接';

  @override
  String get netSearchConnections => '搜索网站、规则或线路';

  @override
  String get netDisconnectAll => '断开全部连接';

  @override
  String get netDisconnectError => '部分连接未能断开，请重试。';

  @override
  String get netConnectionsError => '暂时无法读取连接';

  @override
  String get netConnectionsEmpty => '没有符合条件的连接';

  @override
  String get netDisconnect => '断开连接';

  @override
  String get netExported => '已导出';

  @override
  String get netActionFailed => '操作失败，请重试。';

  @override
  String get netLiveLogs => '实时日志';

  @override
  String get netSearchLogs => '搜索日志';

  @override
  String get netAllLevels => '全部级别';

  @override
  String get netResume => '继续';

  @override
  String get netNewest => '最新在前';

  @override
  String get netOldest => '最早在前';

  @override
  String get netExport => '导出';

  @override
  String get netLogHint => '只在此页打开时记录日志。复制或导出的结果可能包含域名和 IP 地址。';

  @override
  String get netLogsDisabled => '已在高级设置中关闭日志';

  @override
  String get netLogsOffline => '日志连接已断开';

  @override
  String get netLogsEmpty => '暂无匹配的日志';

  @override
  String get netCoreTimeout => '网络连接准备时间过长。请重试或更改连接方式。';

  @override
  String get netGeoRequired => '无法加载地理数据。请在「高级」中更新，或重新安装播放器。';

  @override
  String get netRuleRejected => '当前规则拒绝访问测速地址。请更换测速地址或调整规则后重试。';

  @override
  String get netRuleProbe => '按当前规则无法打开测速地址，请检查连接方式或更换测速地址。';

  @override
  String get netStaleSelection => '正在使用的策略组选择已失效。请在「订阅」中手动更新并确认重置。';

  @override
  String get netManualSelect => '手动选择';

  @override
  String get netAutoTest => '自动测速';

  @override
  String get netFallback => '故障转移';

  @override
  String get netBalance => '负载均衡';

  @override
  String netRulesEnabled(int rules) {
    return '已启用 $rules 条订阅规则';
  }

  @override
  String netGlobalProxy(Object selected) {
    return '全局出口 · $selected';
  }

  @override
  String get netRule => '规则';

  @override
  String get netGlobal => '全局';

  @override
  String get netGlobalOnly => '当前订阅没有可用的规则，仅支持全局模式。';

  @override
  String get netSearchNodes => '搜索分组或节点';

  @override
  String get clearSearch => '清除搜索';

  @override
  String get netFeedOrder => '订阅顺序';

  @override
  String get netSortName => '按名称排序';

  @override
  String get netSortLatency => '按延迟排序';

  @override
  String get netTestAll => '全部测速';

  @override
  String get netExpandAll => '全部展开';

  @override
  String get netCollapseAll => '全部收起';

  @override
  String netTesting(int remaining) {
    return '正在测速，还剩 $remaining 个';
  }

  @override
  String get netCurrentGlobal => '当前全局出口';

  @override
  String get netSetGlobal => '设为全局出口';

  @override
  String netTestGroup(Object title) {
    return '分组测速 · $title';
  }

  @override
  String netShowMore(int remaining) {
    return '显示更多（剩余 $remaining 个）';
  }

  @override
  String get netUdpHint => '订阅声明支持 UDP';

  @override
  String get netTestFailed => '失败';

  @override
  String get netTestUrl => '测试地址（HTTPS）';

  @override
  String get netTestTimeout => '超时（1000–30000 毫秒）';

  @override
  String get netRulesUnsupported => '订阅包含不支持的策略，仅导入了节点。';

  @override
  String get netNoRules => '此订阅不含可用规则。';

  @override
  String get netRulesOff => '已停用 · 当前为全局模式';

  @override
  String get netRulesUnused => '已选择规则模式，当前没有服务使用内置代理。';

  @override
  String get netRulesActive => '已启用 · 仅分流使用内置代理的请求';

  @override
  String get netRulesHint => '默认出口和应用分流可在概览中修改。';

  @override
  String get netGoOverview => '前往概览';

  @override
  String get netFeedRules => '订阅规则';

  @override
  String netRulesSummary(int count, int sets) {
    return '$count 条规则 · $sets 个规则集';
  }

  @override
  String get netProxyMode => '代理模式';

  @override
  String netMatchHint(Object selected) {
    return '按订阅顺序匹配，首条命中的规则生效。未命中时使用全局出口 $selected。';
  }

  @override
  String get previousPage => '上一页';

  @override
  String get nextPage => '下一页';

  @override
  String get netSearchRules => '搜索类型、内容或目标';

  @override
  String get netRulesEmpty => '未找到匹配的规则。';

  @override
  String get netAllRequests => '全部请求';

  @override
  String get netCheckFailed => '检测失败';

  @override
  String get netByRules => '按订阅规则分流';

  @override
  String get netActiveFeed => '当前订阅';

  @override
  String get netNoQuota => '未提供套餐流量';

  @override
  String get netRuleMode => '按规则分流';

  @override
  String get netNodeOrGroup => '全局节点或策略组';

  @override
  String get netSwitchProxy => '切换代理';

  @override
  String get netChecks => '网络检测';

  @override
  String get netChecksHint => '检测使用第三方服务的网络出口。查询 IP 会访问 api.ipify.org。';

  @override
  String get netServiceOffline => '网络服务已停止。重新启动后即可更改连接设置。';

  @override
  String get netRetryService => '重试启动网络服务';

  @override
  String get netCore => '网络服务';

  @override
  String get netStarted => '启动时间';

  @override
  String get netOverview => '概览';

  @override
  String get netProxies => '代理';

  @override
  String get netSubscriptions => '订阅';

  @override
  String get netConnections => '连接';

  @override
  String get netRules => '规则';

  @override
  String get netAdvanced => '高级';

  @override
  String get netWindowsWarning => '无法使用 Windows 代理设置。只有使用系统代理的连接会受影响。';

  @override
  String get netGeoRecovery =>
      '地理数据缺失或损坏。点击「更改连接方式」，再点击「确认并连接」，可暂时停用订阅规则并保留节点。';

  @override
  String get netDisableRules => '地理数据缺失或损坏。确认后将暂时停用订阅规则，保留订阅与已选节点。';

  @override
  String get netDeactivateHint => '停用当前订阅并保留列表。单独使用内置代理的服务器将在重新激活前暂停连接。';

  @override
  String get startupReading => '正在读取本地数据…';

  @override
  String get startupFailed => '无法读取本地数据或登录信息。请检查磁盘空间和访问权限后重试。';

  @override
  String get roomRequest => '收到播放请求';

  @override
  String get roomReconnecting => '正在重连';

  @override
  String get roomSyncProblem => '同步遇到问题，点此查看';

  @override
  String get roomSent => '请求已发送';

  @override
  String get roomWaiting => '等待缓冲';

  @override
  String get roomLabel => '房间';

  @override
  String netGroupSummary(int nodes, int groups) {
    return '$nodes 个节点 · $groups 个分组';
  }

  @override
  String netRuleCount(int count) {
    return '$count 条规则';
  }

  @override
  String get roomLoginComplete => '请返回 Seal Player 查看登录结果。';

  @override
  String get roomLoginInvalid => '登录链接无效，请回到 Seal Player 重新登录。';

  @override
  String get roomSignInToJoin => '可以先粘贴邀请链接，登录后再加入房间。';

  @override
  String get roomIgnore => '忽略';

  @override
  String get roomCopyFailed => '复制失败，请选中房间码手动复制。';

  @override
  String get playerPosition => '播放进度';

  @override
  String get roomMainConnection => '实时同步';

  @override
  String get roomBackupConnection => '定时同步';

  @override
  String get netDebug => '调试';

  @override
  String get netInfo => '信息';

  @override
  String get netWarning => '警告';

  @override
  String get netLogError => '错误';

  @override
  String get detailYes => '是';

  @override
  String get detailNo => '否';

  @override
  String get episodeInvalid => '请输入有效的集数。';

  @override
  String unwatchedCount(int count) {
    return '$count 项未看';
  }

  @override
  String get roomJoinTab => '加入房间';

  @override
  String get roomCreateTab => '创建房间';

  @override
  String get roomEmptyChoice => '仅建空房间，稍后选片';

  @override
  String get roomCreateEmpty => '创建房间';

  @override
  String get roomSignedIn => '已登录';

  @override
  String get roomSignedOut => '未登录';

  @override
  String get roomAuthorizing => '请在浏览器中完成登录…';

  @override
  String get roomConnecting => '正在连接房间…';

  @override
  String get roomEntryPolicy => '入房方式';

  @override
  String get roomEntryCode => '凭房间码加入';

  @override
  String get roomEntryPassword => '凭房间码和密码加入';

  @override
  String get roomEntryApproval => '申请通过后加入';

  @override
  String get roomEntryInvite => '仅限一次性邀请';

  @override
  String roomEntryWarning(String method) {
    return '改为「$method」后，之前的申请和邀请都会失效。';
  }

  @override
  String get roomEntrySave => '确认更改';

  @override
  String get roomLocked => '房间已锁定';

  @override
  String get roomUnlocked => '房间已解锁';

  @override
  String get roomAdminLocked => '网站管理员已锁定房间，暂时无法接纳新成员。';

  @override
  String get roomRequests => '入房申请';

  @override
  String get roomRequestsEmpty => '暂时没有人申请加入。';

  @override
  String roomRequestNumber(String device, String number) {
    return '$device · 申请号 $number';
  }

  @override
  String get roomApprove => '同意';

  @override
  String get roomReject => '拒绝';

  @override
  String get roomRequestExpired => '这条申请已过期或已处理。';

  @override
  String get roomCreateInvite => '生成并复制一次性邀请链接';

  @override
  String get roomInviteExpiry => '每条链接限用一次，10 分钟内有效。';

  @override
  String get roomRefreshRequests => '刷新入房申请';

  @override
  String get roomCopyRetry => '复制失败，请重试。';

  @override
  String roomDeviceCount(int online, int total) {
    return '房间设备 · $online/$total 在线';
  }

  @override
  String get roomRemoveMember => '移出房间';

  @override
  String roomRemovePrompt(String device) {
    return '将 $device 所属的成员移出房间？该成员的所有设备都会断开。';
  }

  @override
  String get roomSettingsChanged => '房间设置已更新，请核对后再试。';

  @override
  String get roomPasswordRequired => '请设置房间密码';

  @override
  String get roomWaitingDecision => '等待房主同意';

  @override
  String get roomNotSynced => '当前播放还没有与房间同步。';

  @override
  String get netSwitchTitle => '网络切换';

  @override
  String get netProxyShort => '代理';

  @override
  String get netSystemShort => '系统';

  @override
  String get netOpenFull => '打开完整网络设置';

  @override
  String get netSwitching => '正在切换并检查连接…';

  @override
  String netReadyVersion(String version) {
    return '网络服务 $version 运行中';
  }

  @override
  String get netPing => '延迟';

  @override
  String get netMeasuring => '测速中…';

  @override
  String get netTimedOut => '超时';

  @override
  String get netRate => '实时网速';

  @override
  String netServerSpecific(String server, String mode) {
    return '“$server”单独使用$mode，不跟随默认设置。';
  }

  @override
  String netEmbySpecific(String mode) {
    return 'Emby 单独使用$mode。';
  }

  @override
  String get netFollow => '跟随默认';

  @override
  String get netGoFeeds => '前往订阅管理';

  @override
  String get netUseFeedNow => '启用并切换到代理';

  @override
  String get netPlayerFeeds => '请在设置的“网络”中添加订阅。';

  @override
  String netWindowsAddress(String address) {
    return '系统代理 · $address';
  }

  @override
  String netBypassCount(int count) {
    return '有 $count 条规则会绕过代理。';
  }

  @override
  String get netLocalBypass => '本地地址直连';

  @override
  String get netWindowsHint =>
      '请使用固定的代理地址，并为 HTTP 和 HTTPS 设置相同的地址。这里无法使用自动检测和代理脚本。';

  @override
  String get netRecheck => '重新检测';

  @override
  String get netWindowsSettings => '打开 Windows 代理设置';

  @override
  String get netIpv6 => '允许 IPv6 连接';

  @override
  String netDelayMs(String delay) {
    return '$delay ms';
  }

  @override
  String roomLive(String code) {
    return '一起看 · 房间 $code';
  }

  @override
  String get roomPasswordTooLong => '密码太长，请换一个短一些的密码。';

  @override
  String netUdpBadge(String protocol) {
    return '$protocol · UDP';
  }

  @override
  String get netWindowsOff => '系统代理已关闭';

  @override
  String get netWindowsPending => 'Windows 代理设置有变化。播放结束后，播放器会自动更新连接。';

  @override
  String get netWindowsUnavailable => '无法使用当前的 Windows 代理设置。';

  @override
  String get settingsStartup => '启动时打开页面';

  @override
  String get libraryRemember => '记住每个媒体库上次打开的标签页';

  @override
  String get libraryHideViews => '隐藏媒体库';

  @override
  String get libraryHideResume => '隐藏继续观看';

  @override
  String get libraryHideHero => '隐藏每日推荐';

  @override
  String get libraryDetail => '详情页';

  @override
  String get libraryTitle => '标题样式';

  @override
  String get libraryLogo => '优先显示 Logo';

  @override
  String get libraryText => '仅显示文字';

  @override
  String get libraryBackdrop => '单集详情页背景图';

  @override
  String get libraryEpisode => '优先单集';

  @override
  String get librarySeries => '优先整剧';

  @override
  String get libraryChapters => '显示章节';

  @override
  String get libraryArtwork => '海报与图片';

  @override
  String get libraryRating => '显示评分';

  @override
  String get libraryHideCount => '隐藏未观看集数角标';

  @override
  String get libraryQuality => '图片质量';

  @override
  String get qualityLow => '低';

  @override
  String get qualityMedium => '中';

  @override
  String get qualityHigh => '高';

  @override
  String get qualityOriginal => '原图';

  @override
  String get searchSpecs => '在搜索结果中显示视频规格';

  @override
  String get searchSpecsHint => '有相关信息时，在海报上显示分辨率、HDR 或杜比视界等标签。';

  @override
  String get searchKeep => '记录最近搜索';

  @override
  String get recentSearches => '最近搜索';

  @override
  String get cacheFirst => '优先显示缓存数据';

  @override
  String get cacheFirstHint => '打开页面时先显示上次保存的内容，随后更新。';

  @override
  String get cacheData => '数据缓存';

  @override
  String get cacheImages => '图片缓存';

  @override
  String get cacheDataDays => '数据缓存保留时间';

  @override
  String get cacheImageDays => '图片缓存保留时间';

  @override
  String cacheDays(int days) {
    return '$days 天';
  }

  @override
  String get cacheForever => '永不过期';

  @override
  String get cacheFailed => '无法访问缓存，请稍后重试。';

  @override
  String get settingsAboutPlayer => '关于 Seal Player';

  @override
  String get settingsOperations => '操作与截图';

  @override
  String get settingsPlayCache => '播放缓存';

  @override
  String get settingsWatchSync => '观影记录同步';

  @override
  String get settingsNavOperations => '操作与截图';

  @override
  String get settingsNavWatchSync => '观影记录同步';

  @override
  String get settingsNavBackup => '备份与还原';

  @override
  String get settingsNavPlayback => '播放配置';

  @override
  String get settingsNavPlayCache => '播放缓存';

  @override
  String get settingsNavAbout => '关于 Seal Player';

  @override
  String get settingsSeek => '快进与快退';

  @override
  String get settingsForward => '快进时间';

  @override
  String get settingsRewind => '快退时间';

  @override
  String get settingsHoldRate => '长按右方向键时的倍速';

  @override
  String get settingsAutoplay => '自动连播下一集';

  @override
  String get settingsCountdown => '连播倒计时';

  @override
  String get settingsVolume => '音量';

  @override
  String get settingsVolumeMax => '音量上限';

  @override
  String get settingsVolumeStep => '滚轮和方向键每次调整';

  @override
  String settingsSeconds(int value) {
    return '$value 秒';
  }

  @override
  String get settingsCacheMB => '最大内存缓存';

  @override
  String get settingsCacheSecs => '最大缓存时长';

  @override
  String settingsTraktEnabled(String service) {
    return '同步到 $service';
  }

  @override
  String get settingsWatchedAt => '标记为已观看的进度';

  @override
  String get settingsVideo => '视频';

  @override
  String get settingsDecode => '解码方式';

  @override
  String get decodeSafe => '自动硬解';

  @override
  String get decodeHardware => '强制硬解';

  @override
  String get decodeCopy => '显存拷贝兼容';

  @override
  String get decodeSoftware => '纯软件解码';

  @override
  String get decodeHint => '遇到花屏或黑屏时，可尝试显存拷贝兼容或纯软件解码。';

  @override
  String get settingsRenderer => '视频输出驱动';

  @override
  String get renderModern => '现代渲染';

  @override
  String get renderCompatibility => '传统兼容';

  @override
  String get settingsHDR => 'HDR 画面直通';

  @override
  String get settingsHDRHint => '在支持 HDR 的屏幕上使用，请先在 Windows 中开启 HDR。';

  @override
  String get settingsStereo => '强制输出立体声';

  @override
  String get settingsStereoHint => '将多声道声音混合成左右两个声道。开启后会暂停音频直通。';

  @override
  String get settingsFullscreen => '播放时默认全屏';

  @override
  String get settingsVersions => '首选版本';

  @override
  String get settingsVersionsHint =>
      '每行一个关键词，越靠前越优先。用 /…/ 表示正则表达式。手动选过的版本优先，其余影片没有匹配时播放默认版本。';

  @override
  String get settingsSecond => '在详情页选择次字幕';

  @override
  String get settingsSecondLanguage => '首选次字幕语言';

  @override
  String get settingsSkipButton => '显示跳过按钮';

  @override
  String get settingsSkipAuto => '自动跳过';

  @override
  String get settingsMarkers => '显示章节标记';

  @override
  String get settingsFast => '低质量视频解码';

  @override
  String get settingsFastHint => '降低部分解码工作量，适合播放卡顿的设备。';

  @override
  String get settingsStretch => '拉伸图形字幕以匹配画面';

  @override
  String get settingsStretchHint => '缩放画面后，图形字幕也会随画面调整。';

  @override
  String get settingsPlayerLog => '记录播放器详细日志';

  @override
  String get settingsPlayerLogHint => '排查播放问题时开启。下次播放起生效，日志保存在应用日志目录。';

  @override
  String get settingsOpenLogs => '打开日志目录';

  @override
  String get settingsSubPreview => '星光映在海面上';

  @override
  String get settingsAss => '覆盖 ASS / SSA 字幕样式';

  @override
  String get assOriginal => '不覆盖';

  @override
  String get assScale => '仅缩放';

  @override
  String get assStyle => '覆盖样式';

  @override
  String get assForce => '强制覆盖';

  @override
  String get assPlain => '移除特效';

  @override
  String get settingsOnlineLanguage => '默认在线搜索语言';

  @override
  String get danmakuAppearance => '弹幕样式';

  @override
  String get danmakuLayout => '行数与间距';

  @override
  String get danmakuMaxScroll => '滚动弹幕最大行数';

  @override
  String get danmakuMaxTop => '顶部弹幕最大行数';

  @override
  String get danmakuMaxBottom => '底部弹幕最大行数';

  @override
  String get danmakuSpacing => '行间距';

  @override
  String get danmakuSyncSpeed => '弹幕速度跟随播放倍速';

  @override
  String get danmakuBadRegex => '有些正则表达式写法有误，已跳过。请检查斜线内的内容。';

  @override
  String get danmakuMatchSettings => '弹幕匹配';

  @override
  String get danmakuRemember => '记住手动选择的弹幕';

  @override
  String get danmakuForget => '清除已记住的弹幕匹配';

  @override
  String get danmakuForgot => '已清除所有手动匹配。';

  @override
  String get danmakuForgetFailed => '清除匹配失败，请重试。';

  @override
  String get danmakuConvert => '简繁体转换';

  @override
  String get danmakuUnchanged => '不转换';

  @override
  String get danmakuSimplified => '转为简体';

  @override
  String get danmakuTraditional => '转为繁体';

  @override
  String get danmakuSources => '弹幕来源';

  @override
  String get danmakuSourcesHint => '按列表顺序尝试已启用的来源。自定义来源需兼容弹弹play，密钥仅供默认来源使用。';

  @override
  String get danmakuSourceAddress => '弹幕服务地址';

  @override
  String get danmakuDefaultSource => '弹弹play（默认）';

  @override
  String get danmakuRestoreSource => '添加默认来源';

  @override
  String get danmakuSourceDuplicate => '这个地址已在列表中。';

  @override
  String get danmakuSourceInvalid => '请填写完整的 HTTP 或 HTTPS 地址，去掉登录信息、问号和井号后的内容。';

  @override
  String get danmakuNoSources => '请先在“设置 > 弹幕”中启用一个弹幕来源。';

  @override
  String get danmakuMoveUp => '上移';

  @override
  String get danmakuMoveDown => '下移';

  @override
  String get danmakuCredentials => '弹弹play 密钥';

  @override
  String get languageSimplifiedChinese => '简体中文';

  @override
  String get languageTraditionalChinese => '繁体中文';

  @override
  String get languageEnglish => '英语';

  @override
  String get languageJapanese => '日语';

  @override
  String get languageKorean => '韩语';

  @override
  String get settingsOnlineLanguageHint =>
      'OpenSubtitles 会按所选语言搜索。ASSRT 会列出所有语言的结果。';

  @override
  String get syncRegistrationPending => '暂未开放，应用注册申请正在审核中。';

  @override
  String get settingsAdapter => 'D3D11 渲染显卡';

  @override
  String get settingsRememberZoom => '记忆画面缩放模式';

  @override
  String get videoZoom => '画面缩放与比例';

  @override
  String get videoFit => '适应窗口';

  @override
  String get videoFill => '填充裁切';

  @override
  String get videoStretch => '拉伸铺满';

  @override
  String get diskCacheLimit => '最大磁盘缓存大小（GB）';

  @override
  String get diskCacheDir => '磁盘缓存目录';

  @override
  String get diskCacheHint => '设为 0 即关闭。播放大文件时可用磁盘缓冲，方便回看。缓存随播放结束清理，无法用于离线播放。';

  @override
  String get diskCacheUsed => '磁盘缓存占用';

  @override
  String get diskCacheClear => '清空磁盘缓存';

  @override
  String get diskCacheBusy => '部分文件正在使用，已跳过。';

  @override
  String get settingsSeekPreview => '进度条预览缩略图';

  @override
  String get settingsSeekPreviewHint => '悬停或拖动时显示预览。需要 Emby 服务器已生成缩略图。';

  @override
  String get danmakuExact => '精准匹配（文件前 16 MB 校验）';

  @override
  String get danmakuExactHint => '额外读取视频开头 16 MB，帮助识别番剧和集数。匹配失败时会按片名搜索。';

  @override
  String get danmakuHeat => '进度条弹幕热力图';

  @override
  String get settingsPreloadNext => '预加载下一集';

  @override
  String get preloadNextHint => '临近片尾时提前获取下一集的播放信息，缩短切集等待时间。';

  @override
  String get desktopShortcut => '创建桌面快捷方式';

  @override
  String get createShortcut => '创建快捷方式';

  @override
  String get shortcutCreated => '已在桌面创建 Seal Player 快捷方式。';

  @override
  String get shortcutFailed => '无法创建桌面快捷方式。';

  @override
  String get oauthAccepted => '已授权';

  @override
  String get oauthDenied => '已拒绝';

  @override
  String get oauthFailed => '授权失败';

  @override
  String get oauthReceived => '已收到授权';

  @override
  String get oauthCancelled => '你取消了授权';

  @override
  String get oauthInvalid => '无法完成授权';

  @override
  String get oauthRetry => '如需连接此服务，请返回 Seal Player 再试一次。';

  @override
  String get oauthClose => '现在可以关闭此标签页了。';

  @override
  String get settingsFolderError => '无法打开文件夹，请检查路径和访问权限。';

  @override
  String get settingsUnsaved => '有未保存的更改';

  @override
  String get settingsSaved => '已保存';

  @override
  String get settingsSaveError => '保存失败，请重试。';

  @override
  String get searchClearHistory => '清空历史';

  @override
  String get searchRemoveHistory => '删除这条搜索记录';

  @override
  String get searchInProgress => '正在搜索';

  @override
  String get offlineCloseTitle => '还有影片正在下载';

  @override
  String get offlineCloseBody => '要在后台继续下载，还是暂停下载并退出？';

  @override
  String get offlineTray => '最小化到托盘继续下载';

  @override
  String get offlineExit => '暂停下载并退出';

  @override
  String get offlineHidden => '正在后台继续下载，点击托盘图标可返回。';

  @override
  String get offlineCompleted => '下载完成';

  @override
  String get offlineAllCompleted => '全部下载完成';

  @override
  String get offlineDirectory => '下载保存目录';

  @override
  String get offlineDirectoryHint => '更改目录只对新下载生效。已有的影片仍从原目录播放。';

  @override
  String get offlineSlots => '最大同时下载数';

  @override
  String get offlineSlotsHint => '默认一次下载 1 个文件，减少被服务器限速的可能。';

  @override
  String get offlineLimit => '限制下载速度';

  @override
  String get offlineRate => '下载总限速（MB/s）';

  @override
  String get offlineDefaultSubtitles => '默认同时下载外挂字幕';

  @override
  String get offlineCloseAction => '有下载任务时关闭窗口';

  @override
  String get offlineStart => '开始下载';

  @override
  String get offlineChooseVersion => '选择片源版本（已同步详情页选择）';

  @override
  String get offlineResources => '离线伴随资源';

  @override
  String get offlineSubtitles => '同时下载外挂字幕';

  @override
  String get offlineArtwork => '保存封面、背景图与章节标记';

  @override
  String offlineSaveTo(Object path) {
    return '保存目录：$path';
  }

  @override
  String offlineSpaceLeft(Object size) {
    return '剩余 $size';
  }

  @override
  String get offlineBatch => '批量离线下载';

  @override
  String get offlineSeason => '下载本季';

  @override
  String get offlineUnwatched => '仅选未看';

  @override
  String get offlineSelectSeason => '全选可下';

  @override
  String get offlineClear => '清空';

  @override
  String get offlineEpisodeSaved => '已离线';

  @override
  String offlineEpisodeProgress(Object percent) {
    return '观看至 $percent%';
  }

  @override
  String get offlineVersionPolicy => '版本策略：跟随「播放版本偏好」';

  @override
  String offlineSelected(int count) {
    return '已选 $count 集';
  }

  @override
  String offlineEstimate(Object size) {
    return '约 $size';
  }

  @override
  String get offlineAddToQueue => '加入下载队列';

  @override
  String get offlineLoadFailed => '暂时无法获取影片信息，请重试。';

  @override
  String get offlineNoEpisodes => '暂时没有可下载的剧集。';

  @override
  String get offlineLongPath => '目录路径太长，请选择更短的路径。';

  @override
  String get offlineCenter => '离线中心';

  @override
  String get offlineOpen => '打开离线中心（管理全部已下载）';

  @override
  String get offlineAvailable => '支持断网本地播放';

  @override
  String get offlineSettings => '下载设置';

  @override
  String get offlineOpenFolder => '打开下载目录';

  @override
  String offlineStorage(Object size) {
    return '离线占用 $size';
  }

  @override
  String offlineSummary(int titles, int files) {
    return '$titles 部 · $files 文件';
  }

  @override
  String get offlineClearFilters => '清空筛选';

  @override
  String get offlineShowHidden => '显示隐藏媒体（仅影响离线下载）';

  @override
  String get offlineHideHidden => '隐藏私密媒体（仅影响离线下载）';

  @override
  String offlineQueueHint(int count) {
    return '最多同时下载 $count 个文件 · 切换代理节点后自动断点续传';
  }

  @override
  String get offlineLocalPlay => '本地播放';

  @override
  String get offlineContinue => '续播';

  @override
  String offlineFrom(Object server) {
    return '来自：$server';
  }

  @override
  String offlineAudio(int count) {
    return '内封 $count 条音轨';
  }

  @override
  String offlineSeries(int count) {
    return '剧集 · 已离线 $count 集';
  }

  @override
  String offlineWatchedTo(Object time) {
    return '观看至 $time';
  }

  @override
  String get offlineWatched => '已看完';

  @override
  String get offlineManageSeries => '展开逐集管理与播放';

  @override
  String get offlineExpand => '展开';

  @override
  String get offlineCollapse => '收起';

  @override
  String get offlineDownloads => '离线下载';

  @override
  String get offlinePlay => '离线播放';

  @override
  String get offlineRecent => '最近已下载（可断网播放）';

  @override
  String offlineRunning(int count) {
    return '正在下载 ($count)';
  }

  @override
  String offlineTimeLeft(Object duration) {
    return '剩余约 $duration';
  }

  @override
  String offlineMinutesSeconds(int minutes, int seconds) {
    return '$minutes 分 $seconds 秒';
  }

  @override
  String get offlineWaiting => '队列等待中';

  @override
  String offlineQueuePosition(int position) {
    return '排队 #$position';
  }

  @override
  String offlineSubtitleCount(int count) {
    return '含 $count 条外挂字幕';
  }

  @override
  String offlineDriveFree(Object drive, Object size) {
    return '$drive 盘剩余 $size';
  }

  @override
  String offlineDiskFree(Object size) {
    return '磁盘剩余 $size';
  }

  @override
  String get offlineEmptyHint => '在电影或剧集详情页点击下载，即可断网本地播放，联网后自动回传进度。';

  @override
  String offlineTasks(int count) {
    return '下载任务 ($count)';
  }

  @override
  String get offlineDone => '已下载';

  @override
  String get offlineActive => '下载中';

  @override
  String get offlineQueued => '排队中';

  @override
  String get offlinePaused => '已暂停';

  @override
  String get offlineConnecting => '重新连接中';

  @override
  String get offlineVerifying => '正在检查文件';

  @override
  String get offlineFailed => '下载失败';

  @override
  String get offlineMissing => '本地文件缺失';

  @override
  String get offlineRemove => '清理记录';

  @override
  String get offlineCancel => '取消下载';

  @override
  String get offlineDelete => '删除本地文件';

  @override
  String get offlineConfirmDelete => '确定删除这部影片的本地文件和下载记录吗？';

  @override
  String get offlineConfirmCancel => '取消后将删除已下载的部分。';

  @override
  String get offlinePause => '暂停下载';

  @override
  String get offlineResume => '继续下载';

  @override
  String get offlinePauseAll => '全部暂停';

  @override
  String get offlineResumeAll => '全部继续';

  @override
  String get offlineEmpty => '还没有离线影片';

  @override
  String get offlineNoTasks => '当前没有下载任务';

  @override
  String get offlineSearch => '搜索已下载的影片';

  @override
  String get offlineAll => '全部服务器';

  @override
  String get offlineNoResults => '没有找到匹配的影片';

  @override
  String get offlinePending => '进度待回传';

  @override
  String get offlineSynced => '进度已同步';

  @override
  String get offlineSync => '立即同步进度';

  @override
  String get offlineUsed => '本地已占';

  @override
  String get offlineFree => '剩余空间';

  @override
  String get offlineSpace => '空间不足。请清理磁盘或更换下载目录，并预留 512 MB。';

  @override
  String get offlineFat => '这个磁盘无法保存 4 GB 或更大的文件，请换一个磁盘。';

  @override
  String get offlineDisk => '无法访问下载目录，请检查磁盘和文件夹权限。';

  @override
  String get offlineUnsupported => '暂不支持直播或纯 HLS 分片流离线下载。';

  @override
  String get offlineInvalid => '收到的文件无法播放，请重试或换个版本。';

  @override
  String get offlineSizeError => '文件大小与预期不符，请重试。';

  @override
  String get offlineNetwork => '连接中断，请检查网络后重试。';

  @override
  String get offlineSource => '找不到这个版本，请检查服务器或重新选择版本。';

  @override
  String get offlineBusy => '影片正在播放，请先停止播放。';

  @override
  String get offlineUnknown => '暂时未知';

  @override
  String get offlineEnter => '进入离线模式';

  @override
  String get offlinePlaybackError => '无法播放本地文件。请检查下载目录或重新下载。';

  @override
  String get trayHidden => '已收起到系统托盘，点击托盘图标可重新打开。';

  @override
  String get navDiscover => '探索';

  @override
  String get seerrMovies => '电影';

  @override
  String get seerrTv => '电视节目';

  @override
  String get seerrRequests => '请求';

  @override
  String get seerrMovie => '电影';

  @override
  String get seerrWatch => '去观看';

  @override
  String get seerrLoadFailed => '暂时无法加载，请稍后重试。';

  @override
  String get seerrAvailable => '已入库';

  @override
  String get seerrPartial => '部分可用';

  @override
  String get seerrProcessing => '处理中';

  @override
  String get seerrPending => '待审批';

  @override
  String get seerrFailed => '失败';

  @override
  String get seerrDeclined => '已拒绝';

  @override
  String get seerrRequest => '发起请求';

  @override
  String get seerrRequest4k => '请求 4K';

  @override
  String get seerrSearchHint => '搜索电影、电视节目...';

  @override
  String get seerrSetup => '尚未配置 Seerr 求片地址';

  @override
  String seerrSetupHint(Object name) {
    return '为「$name」添加 Seerr 地址，即可用当前 Emby 账号探索新片、发起请求并查看审批进度。';
  }

  @override
  String get seerrEditServer => '前往服务器设置';

  @override
  String get seerrVerify => '验证 Emby 账号';

  @override
  String get seerrVerifyHint =>
      '请输入当前账号的 Emby 密码。密码会加密保存在这台电脑上，之后 Seerr 会自动登录。';

  @override
  String get seerrVerifyAction => '验证并登录';

  @override
  String get seerrVerifyRejected => '无法登录 Seerr，请核对账号和密码。';

  @override
  String get seerrConnectionHint => '请检查 Seerr 地址和网络连接。';

  @override
  String get discoverSearchScope => '探索库';

  @override
  String get seerrConnected => '已连接';

  @override
  String get seerrModerator => '可审批请求';

  @override
  String get seerrRecentMedia => '最新添加';

  @override
  String get seerrRecentRequests => '最新请求';

  @override
  String get seerrSeeRequests => '查看全部请求';

  @override
  String get seerrTrending => '热门趋势';

  @override
  String get seerrPopularMovies => '热门电影';

  @override
  String get seerrUpcomingMovies => '即将上映电影';

  @override
  String get seerrPopularShows => '热门剧集';

  @override
  String get seerrUpcomingShows => '即将播出剧集';

  @override
  String get seerrMore => '查看详情';

  @override
  String get seerrNoTitles => '没有找到影片';

  @override
  String get seerrTryFilters => '换一种类型试试看。';

  @override
  String get seerrTryQuery => '试试其他片名或更短的关键词。';

  @override
  String seerrSearchTitle(Object term) {
    return '搜索结果 · $term';
  }

  @override
  String get seerrSortPopularity => '人气最高';

  @override
  String get seerrSortRating => '评分最高';

  @override
  String get seerrSortNew => '最新上映';

  @override
  String get seerrSortOld => '最早上映';

  @override
  String get seerrBackPage => '上一页';

  @override
  String get seerrNextPage => '下一页';

  @override
  String get seerrWatchNotFound => '当前账号无法观看这部影片，请检查媒体库或访问权限。';

  @override
  String get seerrWatchFound => '原来的链接已失效，已在媒体库中找到这部影片。';

  @override
  String get seerrRequestEmpty => '还没有请求';

  @override
  String get seerrRequestEmptyHint => '选择喜欢的电影或电视节目即可发起请求。';

  @override
  String get seerrConfigTitle => 'Seerr 求片地址（可选）';

  @override
  String get seerrConfigAccount => '使用当前 Emby 账号登录';

  @override
  String get seerrConfigExample => '例如 https://seerr.example.com';

  @override
  String get seerrConfigTrust => '忽略此服务的证书错误';

  @override
  String get seerrConfigNetwork => '沿用此服务器的网络设置';

  @override
  String get seerrConfigPrivacy => '仅填写你信任的地址。密码会加密保存在本机，用于自动登录 Seerr。';

  @override
  String get seerrConfigInvalid =>
      '请填写有效的 Seerr 地址，例如 https://example.com/seerr。';

  @override
  String get seerrConfigPassword => '请返回上页填写 Emby 密码，再登录 Seerr。';

  @override
  String get seerrConfigRejected => 'Seerr 登录失败。请确认此账号可以使用 Emby 登录 Seerr。';

  @override
  String get seerrConfigUnavailable => '无法连接到 Seerr，请检查求片地址和网络设置。';

  @override
  String get seerrConfigCertificate => 'Seerr 的证书不受信任。请核实地址和证书后重试。';

  @override
  String get seerrConfigConnected => 'Emby 和 Seerr 登录成功。保存后将自动续期。';

  @override
  String get seerrReqAllTypes => '全部类型';

  @override
  String get seerrReqScopeManage => '可查看和管理所有人的请求';

  @override
  String get seerrReqScopeView => '可查看所有人的请求';

  @override
  String get seerrReqScopeMine => '仅显示我的请求';

  @override
  String get seerrReqEmpty => '没有符合条件的请求';

  @override
  String get seerrReqStatus => '状态';

  @override
  String get seerrReqMine => '当前账号';

  @override
  String get seerrReqNoActions => '暂无可用操作';

  @override
  String get seerrReqApprove => '批准';

  @override
  String get seerrReqDecline => '拒绝';

  @override
  String get seerrReqEdit => '编辑';

  @override
  String get seerrReqDelete => '删除记录';

  @override
  String get seerrReqCancel => '取消请求';

  @override
  String get seerrReqKeep => '保留请求';

  @override
  String get seerrReqConfirmDelete => '确定要删除这条请求记录吗？删除后无法恢复。';

  @override
  String get seerrReqConfirmCancel => '确定要取消这条请求吗？';

  @override
  String get seerrReqApproved => '已批准请求';

  @override
  String get seerrReqDeclined => '已拒绝请求';

  @override
  String get seerrReqRetried => '已重新提交请求';

  @override
  String get seerrReqDeleted => '已删除请求记录';

  @override
  String get seerrReqCancelled => '已取消请求';

  @override
  String get seerrReqSaved => '已保存修改';

  @override
  String get seerrReqSavedAndApproved => '已保存修改并批准请求';

  @override
  String get seerrReqSubmitted => '已提交请求';

  @override
  String get seerrReqActionFailed => '操作失败，请刷新请求列表后重试。';

  @override
  String get seerrReqSaveFailed => '未能保存修改，请检查选择后重试。';

  @override
  String get seerrReqApprovalFailed => '已保存修改，但批准失败。请在请求列表中重试。';

  @override
  String get seerrReqSubmitFailed => '提交失败，请检查请求额度和影片状态后重试。';

  @override
  String get seerrReqUnavailable => '当前无法请求此版本。请刷新后查看入库和请求状态。';

  @override
  String get seerrReqEditTitle => '编辑请求';

  @override
  String get seerrReqCreateMovie => '发起电影请求';

  @override
  String get seerrReqCreateTv => '发起剧集请求';

  @override
  String get seerrReqSelectSeasons => '选择要请求的季';

  @override
  String get seerrReqSelectAll => '全选可请求的季';

  @override
  String get seerrReqClear => '清空选择';

  @override
  String get seerrReqResolution => '清晰度';

  @override
  String get seerrReqStandard => '标准';

  @override
  String get seerrReqAdvanced => '高级选项';

  @override
  String get seerrReqService => '目标服务器';

  @override
  String get seerrReqQuality => '质量配置';

  @override
  String get seerrReqRoot => '根目录';

  @override
  String get seerrReqLanguage => '语言配置';

  @override
  String get seerrReqServicesFailed => '无法加载服务器配置，请重试。';

  @override
  String get seerrReqNoServices => '此版本暂无可选服务器，将使用默认配置。';

  @override
  String get seerrReqSave => '保存修改';

  @override
  String get seerrReqSaveApprove => '保存并批准';

  @override
  String get seerrReqSubmit => '提交请求';

  @override
  String get seerrDetailUntitled => '未命名影片';

  @override
  String get seerrDetailRemaining => '请求剩余季';

  @override
  String get seerrDetailNotRequested => '未请求';

  @override
  String get seerrDetailWatch4k => '在 Seal Player 中观看 4K 版';

  @override
  String get seerrDetailSeasons => '季信息与入库状态';

  @override
  String get seerrDetailLocked => '已入库或已请求的季会自动锁定';

  @override
  String get seerrDetailSpecials => '特别篇';

  @override
  String seerrDetailSeason(int number) {
    return '第 $number 季';
  }

  @override
  String seerrDetailSeasonCount(int count) {
    return '共 $count 季';
  }

  @override
  String seerrDetailEpisode(int number) {
    return '第 $number 集';
  }

  @override
  String get seerrDetailRecommended => '相关推荐';

  @override
  String get seerrDetailStandard => '普通版';

  @override
  String get seerrDetailUnavailable => '未入库';

  @override
  String get seerrDetailRequested => '已请求';

  @override
  String get seerrDetailPartial => '部分入库';

  @override
  String get seerrDetailOverview => '简介';

  @override
  String get seerrDetailCast => '演员阵容';

  @override
  String get seerrDetailCreator => '创作人';

  @override
  String get seerrDetailEditor => '剪辑';

  @override
  String get seerrDetailScreenplay => '剧本';

  @override
  String get seerrDetailStory => '故事';

  @override
  String get seerrDetailExecutiveProducer => '执行制片人';

  @override
  String get seerrDetailCoProducer => '联合制片人';

  @override
  String get seerrDetailFullCrew => '查看全部主创';

  @override
  String get seerrDetailKeywords => '关键词';

  @override
  String get seerrDetailOriginalTitle => '原名';

  @override
  String get seerrDetailReleaseStatus => '发行状态';

  @override
  String get seerrDetailAirStatus => '播出状态';

  @override
  String get seerrDetailReleaseDate => '上映日期';

  @override
  String get seerrDetailFirstAirDate => '首播日期';

  @override
  String get seerrDetailLastAirDate => '末次播出';

  @override
  String get seerrDetailBudget => '预算';

  @override
  String get seerrDetailRevenue => '票房';

  @override
  String get seerrDetailOriginalLanguage => '原始语言';

  @override
  String get seerrDetailCountries => '制作国家';

  @override
  String get seerrDetailCompanies => '制作公司';

  @override
  String get seerrDetailCollection => '所属合集';

  @override
  String get seerrDetailNetworks => '电视网';

  @override
  String get seerrDetailStreaming => '订阅平台';

  @override
  String get seerrDetailTotalEpisodes => '总集数';

  @override
  String get seerrDetailLatestEpisode => '最近一集';

  @override
  String seerrDetailEpisodeRuntime(int minutes) {
    return '每集 $minutes 分钟';
  }

  @override
  String get seerrDetailReleased => '已上映';

  @override
  String get seerrDetailReturning => '连载中';

  @override
  String get seerrDetailEnded => '已完结';

  @override
  String get seerrDetailCanceled => '已取消';

  @override
  String get seerrDetailPlanned => '筹备中';

  @override
  String get seerrDetailInProduction => '制作中';

  @override
  String get seerrDetailPostProduction => '后期制作中';

  @override
  String get seerrDetailPilot => '试播';

  @override
  String get seerrDetailRumored => '传闻中';
}
