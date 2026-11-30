// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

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
  String get errorCertificate =>
      '服务器的证书不受信任。如果这是你自己的服务器（比如用了自签名证书），可以在“设置 › 网络”里开启“忽略 Emby 服务器的证书错误”。';

  @override
  String errorServer(int code) {
    return '服务器返回了错误（$code）。请稍后重试。';
  }

  @override
  String get emptyList => '这里还没有内容';

  @override
  String get sortName => '按名称';

  @override
  String get sortDateAdded => '按加入时间';

  @override
  String get sortReleaseDate => '按上映时间';

  @override
  String get sortRating => '按评分';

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
  String get proxyEmby => 'Emby 服务器走代理';

  @override
  String get proxyEmbyHint => '包括接口、图片和视频流。';

  @override
  String get proxyOthers => '第三方服务走代理';

  @override
  String get proxyOthersHint => 'Trakt、OpenSubtitles、ASSRT、弹弹play 和 WebDAV。';

  @override
  String get proxyHint => '只支持 HTTP 代理，不支持 SOCKS。改动对之后的请求和下一次播放生效。';

  @override
  String get settingsCertificates => '证书';

  @override
  String get certificatesIgnore => '忽略 Emby 服务器的证书错误';

  @override
  String get certificatesHint => '只在服务器使用自签名证书时开启。';

  @override
  String get certificatesConfirmTitle => '忽略证书错误？';

  @override
  String get certificatesConfirmBody =>
      '开启后，应用不再核实 Emby 服务器的身份。别人可以冒充你的服务器，截获你的登录信息。';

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
