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
    return '$count 项目';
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
  String get accountUnavailable => '此服务器账号已移除。';

  @override
  String get switchSearchToAll => '当前仅搜索此服务器。点击搜索全部服务器。';

  @override
  String get switchSearchToCurrent => '当前搜索全部服务器。点击仅搜索此服务器。';

  @override
  String get searchCurrent => '搜索当前服务器';

  @override
  String get panelEnable => '启用本机面板';

  @override
  String get panelHint => '在默认浏览器中打开，授权 30 分钟。停止面板不会停止播放。';

  @override
  String get panelOpen => '打开面板';

  @override
  String get panelStop => '停止面板';

  @override
  String get panelCode => '浏览器一次性配对码';

  @override
  String get panelPaired => '浏览器已配对。重新打开可为新标签页配对。';

  @override
  String get panelError => '未能打开经验证的面板，请检查本地安装后重试。';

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
  String get netProbeHint => '测速通过候选节点访问固定的 HTTPS 地址。';

  @override
  String get netEmpty => '尚未添加订阅。';

  @override
  String get netNoMatches => '没有匹配的节点。';

  @override
  String netSummary(int count, int skipped) {
    return '可用节点 $count 个，格式不支持或超出数量限制 $skipped 个';
  }

  @override
  String netSubHttp(int status) {
    return '订阅下载失败（HTTP $status）。请向订阅服务商核对链接是否有效。';
  }

  @override
  String get netSubTimeout => '订阅下载超时。请重试或切换下载线路。';

  @override
  String get netSubTls => '订阅服务器的 TLS 握手失败。请核对系统时间和服务商证书。';

  @override
  String get netSubDownload => '下载线路无法完成订阅请求。请检查网络或切换线路。';

  @override
  String get netSubRoute => '未能启动或验证本地网络内核。请检查安装后重试。';

  @override
  String get netSubRedirect => '订阅重定向无效、不安全或次数过多。请使用服务商提供的最终 HTTPS 链接。';

  @override
  String get netSubSize => '订阅超过 2 MiB 上限。请使用较小的订阅。';

  @override
  String get netSubEncoding => '订阅压缩格式不支持或数据已损坏。请使用未压缩或 gzip 格式。';

  @override
  String get netSubDocument => '订阅内容无法解析。请使用含节点列表的 Clash 订阅或节点链接列表。';

  @override
  String get netSubNodes => '订阅已下载，但没有可导入的节点。请检查订阅格式、节点协议和传输选项。';

  @override
  String get netSubDuplicate => '这个订阅地址已存在。要重新下载，请选择已有订阅并更新。';

  @override
  String get netSubFull => '最多可保存 32 个订阅。请先移除不再使用的订阅。';

  @override
  String get netSubProbe => '候选节点未通过 HTTPS 连通性验证。请重试或选择其他节点。';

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
  String get netAutoHint => '自动更新经当前节点依次刷新启用的订阅，不会自行改走救援线路。';

  @override
  String get netRoute => '出口模式';

  @override
  String get netSetupTitle => '设置网络连接';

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
  String get netNeedNode => '请先添加订阅并选择节点。';

  @override
  String get netPlaying => '此更改需要重启网络内核，请在停止播放后重试。';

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
  String get netStarting => '正在启动并验证本机网络内核…';

  @override
  String get netError => '本机网络内核启动或端口验证失败，未连接媒体库。';

  @override
  String get netSystemError => '当前上游不可用或其规则无法准确映射，请选择其他连接方式。';

  @override
  String get netFetchError => '未加载到支持的节点。请核对 HTTPS 地址、订阅格式和下载线路。';

  @override
  String get netEdit => '更改连接方式';

  @override
  String get netActive => '本机 mihomo 内核已就绪';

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
  String get errorUnauthorized => '登录已失效。请在服务器页移除该服务器后重新登录。';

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
  String get loginSubtitle => '登录你的 Emby 服务器';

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
  String get serverRemoveBody => '会删除本机保存的登录信息和线路。服务器上的观看记录不受影响。';

  @override
  String get serverCurrent => '当前使用';

  @override
  String get serverUse => '切换到此服务器';

  @override
  String get serverRoutes => '线路';

  @override
  String get routeAdd => '添加线路';

  @override
  String get routeRemove => '删除线路';

  @override
  String get routeName => '线路名称';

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
  String get playerMore => '更多播放工具';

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
  String get playerSecondSubtitle => '第二字幕';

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
  String get playerSlow => '加载较慢。可返回后在服务器页切换线路。';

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
  String get onlineSubNeedsKey => '还没有填这个来源的密钥。请到 设置 > 字幕与弹幕 填写。';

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
  String get subStyleAssNote => '这些样式只作用于纯文本字幕（如 SRT）。ASS 特效字幕保持原样。';

  @override
  String get subStyleDelay => '字幕延迟';

  @override
  String get subStyleFontSize => '字号';

  @override
  String get subStyleScale => '缩放';

  @override
  String get subStylePosition => '位置';

  @override
  String get subStyleSecondPosition => '第二字幕位置';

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
      '还没有填弹弹play 的 AppId 和 AppSecret。请到 设置 > 字幕与弹幕 填写。';

  @override
  String get danmakuLoading => '正在加载弹幕…';

  @override
  String danmakuLoaded(String title, int count) {
    return '$title · $count 条';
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
  String get danmakuKeywordsHint => '用逗号或换行分隔';

  @override
  String get settingsPlayback => '播放';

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
  String get settingsMpvConf => '自定义 mpv 选项';

  @override
  String get settingsMpvConfHint => '每行一个 名称=值，与 mpv.conf 写法相同。下次播放时生效。';

  @override
  String settingsMpvConfIgnored(String names) {
    return '以下选项由应用控制，已忽略：$names';
  }

  @override
  String get settingsOnlineSub => '在线字幕';

  @override
  String get settingsOpenSubtitlesKey => 'OpenSubtitles API Key';

  @override
  String get settingsAssrtToken => 'ASSRT Token';

  @override
  String get settingsDanmaku => '弹幕';

  @override
  String get settingsDandanAppId => '弹弹play AppId';

  @override
  String get settingsDandanAppSecret => '弹弹play AppSecret';

  @override
  String get settingsSecretsHint => '密钥经 Windows DPAPI 加密后单独存放，不写入设置文件。';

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
  String get settingsGroupApplication => '应用';

  @override
  String get settingsGroupPlayback => '播放体验';

  @override
  String get settingsSubtitlesDanmaku => '字幕与弹幕';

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
  String get proxyOthersHint => 'Trakt、OpenSubtitles、ASSRT、弹弹play 和 WebDAV。';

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
  String get traktHint => '登录后，每看完一部电影或一集，就把它记到你的 Trakt 观看历史。在详情页标记为已看时也会记录。';

  @override
  String get traktSignIn => '登录 Trakt';

  @override
  String get traktSignOut => '退出登录';

  @override
  String get traktSignedIn => '已登录 Trakt';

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
  String get traktBrowserSteps => '浏览器会打开 Trakt 的登录页。在网页上完成后，回到这个窗口。';

  @override
  String get traktSignInUnavailable => '无法启动本机登录监听。请改用设备码。';

  @override
  String get traktRequesting => '正在向 Trakt 申请验证码…';

  @override
  String get traktSteps => '在浏览器打开下面的网址，登录 Trakt 后输入这个验证码：';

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
  String get traktBrowserTimeout => 'Trakt 长时间没有响应。请重试。';

  @override
  String get traktFailed => '无法向 Trakt 申请验证码。请检查 Client ID 和网络后重试。';

  @override
  String get backupHint =>
      '备份包含服务器和登录信息、应用设置，以及各项服务的密钥。不包含观看记录，观看记录保存在 Emby 服务器上。';

  @override
  String get backupPassword => '备份密码（选填）';

  @override
  String get backupPasswordHint =>
      '填了密码，备份文件会被加密；还原它时在这里填同一个密码。不填密码时，文件里的登录令牌和密钥没有加密，请妥善保管。';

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
  String get restoreConfirmBody => '还原会覆盖现有的服务器、设置和密钥，然后回到首页。';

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
    return '版本 $version';
  }

  @override
  String aboutPlayer(String version) {
    return '播放核心：$version';
  }

  @override
  String get settingsLogs => '日志';

  @override
  String get settingsLogsHint => '日志里的令牌和密码已打码。反馈问题时请附上最新的日志文件。';

  @override
  String get settingsCache => '缓存';

  @override
  String get settingsCacheHint => '删除缓存的图片和列表数据。登录信息和设置不受影响。';

  @override
  String get settingsClearCache => '清除缓存';

  @override
  String get settingsCacheCleared => '缓存已清除。';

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
  String get traktNeedsClientId => '此版本没有内置 Trakt Client ID，暂时无法登录。';
}
