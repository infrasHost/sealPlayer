// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => 'SealPlayer';

  @override
  String get home => '首页';

  @override
  String get favoriteMovies => '电影';

  @override
  String get favoriteSeries => '剧集';

  @override
  String get favoriteEpisodes => '单集';

  @override
  String get favoriteCollections => '合集';

  @override
  String get favoritePeople => '演职人员';

  @override
  String get favoriteChannels => '频道';

  @override
  String get favoriteVideos => '视频';

  @override
  String get favorites => '收藏';

  @override
  String get aggregate => '聚合视界';

  @override
  String get servers => '服务器';

  @override
  String get addServer => '添加服务器';

  @override
  String get settings => '设置';

  @override
  String get search => '搜索';

  @override
  String get searchHint => '搜索电影、剧集、单集…';

  @override
  String get libraries => '媒体库';

  @override
  String get continueWatching => '继续观看';

  @override
  String get latestAdded => '最新加入';

  @override
  String get retry => '重试';

  @override
  String get offline => '离线内容';

  @override
  String get noContent => '这里还没有内容';

  @override
  String get all => '全部';

  @override
  String get movies => '电影';

  @override
  String get series => '剧集';

  @override
  String get episodes => '单集';

  @override
  String get videos => '视频';

  @override
  String get collections => '合集';

  @override
  String get people => '演职人员';

  @override
  String get play => '播放';

  @override
  String get resume => '继续播放';

  @override
  String get enterServerAddress => '请输入服务器地址';

  @override
  String get serverAddressFormatError => '服务器地址格式错误';

  @override
  String get backupAndRestore => '备份与还原';

  @override
  String get backupSettings => '同时备份本机设置';

  @override
  String get backupSettingsDescription => '除服务器外，同时把本机的应用设置写入备份';

  @override
  String get backup => '备份';

  @override
  String get backupToLocal => '备份到本地';

  @override
  String get backupToLocalDescription => '将所有服务器保存为 JSON 文件';

  @override
  String get restoreFromLocal => '从本地还原';

  @override
  String get restoreFromLocalDescription => '选择本地配置文件进行还原';

  @override
  String get webDavConfig => 'WebDAV 配置';

  @override
  String get webDavConfigDescription => '设置 WebDAV 服务器地址、帐号和文件路径';

  @override
  String get webDavFilePath => '文件路径';

  @override
  String get enterWebDavFilePath => '请填写文件路径';

  @override
  String get backupToWebDav => '备份到 WebDAV';

  @override
  String get backupToWebDavDescription => '保存配置文件到 WebDAV';

  @override
  String get backupToWebDavWarning => '相同文件路径下的备份将被覆盖';

  @override
  String get restoreFromWebDav => '从 WebDAV 还原';

  @override
  String get restoreFromWebDavDescription => '从 WebDAV 获取配置文件并进行还原';

  @override
  String get backupPrivacyNote =>
      '备份文件未加密，包含所有服务器访问令牌与凭据（WebDAV 密码、字幕与 Trakt 凭据），请勿外传。';

  @override
  String get webDavHttpsRequired => 'WebDAV 地址必须使用 HTTPS';

  @override
  String get traktReauthRequired => 'Trakt 登录已过期，请重新登录';

  @override
  String get restoreWarning => '还原将覆盖当前已存在的服务器';

  @override
  String get backupSuccess => '备份成功';

  @override
  String get backupFailed => '备份失败';

  @override
  String get restoreSuccess => '还原成功';

  @override
  String get restoreFailed => '还原失败';

  @override
  String get onlineSubtitles => '在线字幕';

  @override
  String get onlineSubtitlesDescription =>
      '播放器可从 OpenSubtitles 和 ASSRT（射手网伪）搜索并下载字幕。两者都需要你自己的凭据：opensubtitles.com 的免费 API Key（Consumers 页面申请）以及 assrt.net 用户面板中的 Token。';

  @override
  String get openSubtitlesApiKey => 'OpenSubtitles API Key';

  @override
  String get openSubtitlesApiKeyDescription =>
      '以 Api-Key 请求头发送；未登录账号每天可下载 5 条字幕';

  @override
  String get assrtToken => 'ASSRT Token';

  @override
  String get assrtTokenDescription => 'assrt.net 提供的 32 位 Token；配额为每分钟 20 次请求';

  @override
  String get externalPlayers => '外部播放器';

  @override
  String get enableExternalMpv => '开启外部 mpv 播放器';

  @override
  String get enableExternalMpvDescription => '开启后详情页中将会显示外部 mpv 播放器按钮';

  @override
  String get externalMpvPath => '外部 mpv 播放器位置';

  @override
  String get externalMpvUseSystemProxy => '外部 mpv 使用系统代理';

  @override
  String get externalMpvUseSystemProxyDescription => '启动外部 mpv 时将套用当前系统代理';

  @override
  String get externalPlayerPathDescription => '未选择则使用环境变量位置';

  @override
  String get externalPlayerPathHint => 'C:\\path\\to\\player.exe';

  @override
  String get selectExternalMpvPath => '选择外部 mpv 播放器位置';

  @override
  String get browse => '浏览';

  @override
  String get playWithExternalMpv => '使用外部 mpv 播放';

  @override
  String externalPlayerNotFound(String executable) {
    return '未找到外部播放器：$executable，请在设置中指定其位置';
  }

  @override
  String get markProgress => '标记为已观看进度';

  @override
  String get removeFromResume => '从继续观看中移除';

  @override
  String get removedFromResume => '已从继续观看中移除';

  @override
  String get moreActions => '更多';

  @override
  String moreFrom(String name) {
    return '更多来自 $name';
  }

  @override
  String lastPlayedOn(String date) {
    return '上次观看 $date';
  }

  @override
  String get showLastPlayedDate => '显示上次观看日期';

  @override
  String get showLastPlayedDateDescription => '在详情页显示该项目上次播放的日期';

  @override
  String get jumpToEpisode => '跳转到指定集数';

  @override
  String get jumpToEpisodeHint => '输入要跳至的集数';

  @override
  String get jump => '跳转';

  @override
  String episodeNotFound(int number) {
    return '本季中没有第 $number 集';
  }

  @override
  String get markPlayed => '标记为已观看';

  @override
  String get markUnplayed => '标记为未观看';

  @override
  String get serverAddress => '服务器地址';

  @override
  String get displayName => '显示名称';

  @override
  String get username => '用户名';

  @override
  String get password => '密码';

  @override
  String get cancel => '取消';

  @override
  String get login => '登录';

  @override
  String get remove => '删除';

  @override
  String get edit => '编辑';

  @override
  String get reconnect => '重新登录';

  @override
  String get general => '通用';

  @override
  String get mediaLibrary => '媒体库';

  @override
  String get player => '播放器';

  @override
  String get interaction => '交互';

  @override
  String get network => '网络';

  @override
  String get about => '关于';

  @override
  String get language => '语言';

  @override
  String get themeMode => '主题模式';

  @override
  String get themeModeDescription => '深色、浅色或跟随系统';

  @override
  String get themeDark => '深色';

  @override
  String get themeLight => '浅色';

  @override
  String get theme => '主题';

  @override
  String get closeToTray => '关闭时最小化到托盘';

  @override
  String get checkUpdatesOnStartup => '启动时检查更新';

  @override
  String get checkUpdatesOnStartupDescription => '每次启动向 GitHub 查询一次最新发布版本';

  @override
  String get checkForUpdates => '检查更新';

  @override
  String get checkingForUpdates => '正在检查更新…';

  @override
  String get upToDate => '已是最新版本';

  @override
  String updateAvailable(String version) {
    return '发现新版本 $version';
  }

  @override
  String get viewRelease => '查看发布页';

  @override
  String get dataCache => '数据缓存';

  @override
  String get imageCache => '图片缓存';

  @override
  String get clearCache => '清空缓存';

  @override
  String get ignoreCertificate => '忽略 SSL 证书校验';

  @override
  String get proxy => 'HTTP 代理';

  @override
  String get save => '保存';

  @override
  String get loading => '正在加载…';

  @override
  String get addServerDescription => '连接 Emby 服务器，凭据仅保存在本机安全存储中';

  @override
  String get reconnectDescription => '此服务器需要重新验证；密码不会被保存';

  @override
  String get displayNameHint => '留空时使用服务器名称';

  @override
  String get requiredField => '此项不能为空';

  @override
  String get note => '备注';

  @override
  String get noteHint => '可选，仅保存在本机';

  @override
  String get serverRoutes => '服务器线路';

  @override
  String get serverRoutesDescription =>
      '同一服务器的其它地址。启动时按顺序（主地址优先）选择首个可用线路；也可在此处或播放器内切换。';

  @override
  String get addRoute => '添加线路';

  @override
  String get routeName => '名称';

  @override
  String get mainRoute => '主地址';

  @override
  String get changePassword => '修改密码';

  @override
  String get currentPassword => '当前密码';

  @override
  String get newPassword => '新密码';

  @override
  String get confirmPassword => '确认新密码';

  @override
  String get passwordMismatch => '两次输入的新密码不一致';

  @override
  String get passwordCurrentWrong => '当前密码不正确';

  @override
  String get passwordChanged => '密码已修改';

  @override
  String get privateServer => '私密服务器';

  @override
  String get privateServerDescription => '设为私密后，隐藏私密服务器时不会出现在服务器列表、聚合页和搜索中';

  @override
  String get showPrivateServers => '显示私密服务器';

  @override
  String get hidePrivateServers => '隐藏私密服务器';

  @override
  String get editServer => '编辑服务器';

  @override
  String get chooseIcon => '选择图标';

  @override
  String get removeServerTitle => '删除服务器';

  @override
  String removeServerMessage(String name) {
    return '确定要删除“$name”吗？本机保存的令牌和该服务器的缓存也会被清除。';
  }

  @override
  String get connected => '已连接';

  @override
  String get connecting => '正在连接';

  @override
  String get reauthRequired => '需要重新登录';

  @override
  String get manageServer => '管理服务器';

  @override
  String get noServers => '尚未添加服务器';

  @override
  String get partialFailure => '部分服务器暂时不可用，已保留其余结果';

  @override
  String get staleCacheNotice => '正在显示离线缓存；播放和修改操作已停用';

  @override
  String get enterSearch => '输入关键字开始搜索';

  @override
  String get noSearchResults => '没有找到相关内容';

  @override
  String get serverFilter => '服务器';

  @override
  String get typeFilter => '类型';

  @override
  String get sort => '排序';

  @override
  String get newest => '最新加入';

  @override
  String get nameSort => '名称';

  @override
  String get back => '返回';

  @override
  String get scrollLeft => '向左滚动';

  @override
  String get scrollRight => '向右滚动';

  @override
  String get minimize => '最小化';

  @override
  String get maximize => '最大化';

  @override
  String get restore => '还原';

  @override
  String get close => '关闭';

  @override
  String get items => '项';

  @override
  String get loadingFailed => '加载失败';

  @override
  String get searchAcrossServers => '并发搜索所有已登录服务器';

  @override
  String get settingsDescription => '仅显示当前可用且会实际生效的选项';

  @override
  String get languageAndAppearance => '语言与外观';

  @override
  String get languageDescription => '跟随系统或固定界面语言';

  @override
  String get followSystem => '跟随系统';

  @override
  String get accentColor => '强调色';

  @override
  String get compactDensity => '紧凑界面密度';

  @override
  String get compactDensityDescription => '减少控件和列表间距';

  @override
  String get behavior => '应用行为';

  @override
  String get closeToTrayDescription => '关闭窗口后继续在系统托盘运行';

  @override
  String get startupPage => '启动页面';

  @override
  String get homeModules => '首页模块';

  @override
  String get enabledLibraries => '启用的媒体库';

  @override
  String get enabledLibrariesDescription => '按服务器控制首页和媒体库中显示的内容';

  @override
  String get allLibrariesEnabled => '全部媒体库已启用';

  @override
  String enabledLibraryCount(int count) {
    return '已启用 $count 个媒体库';
  }

  @override
  String get selectAtLeastOneLibrary => '至少保留一个媒体库';

  @override
  String get showHero => '每日推荐';

  @override
  String get showHeroDescription => '首页顶部随机推荐未观看的影片，每天更新';

  @override
  String get recommendFilter => '每日推荐过滤';

  @override
  String get recommendFilterDescription => '符合过滤等级或类型的影片将不再出现在每日推荐中，多个条目用换行分隔';

  @override
  String get posterRatings => '海报显示评分';

  @override
  String get artworkAndCache => '图片与缓存';

  @override
  String get imageQuality => '图片质量';

  @override
  String get low => '低';

  @override
  String get medium => '中';

  @override
  String get high => '高';

  @override
  String get original => '原始';

  @override
  String get offlineCacheDescription => '服务器不可用时允许浏览已缓存数据';

  @override
  String get cacheRetention => '缓存有效期';

  @override
  String get days => '天';

  @override
  String get clearCacheDescription => '清除 API 数据与封面图片缓存';

  @override
  String get cacheCleared => '缓存已清空';

  @override
  String get playbackAndRendering => '播放与渲染';

  @override
  String get hardwareDecode => '硬件解码';

  @override
  String get hardwareDecodeDescription => '使用安全预设，失败时自动回退';

  @override
  String get renderQuality => '渲染质量';

  @override
  String get balanced => '均衡';

  @override
  String get quality => '高质量';

  @override
  String get compatibility => '兼容';

  @override
  String get displayPriority => '显示优先级';

  @override
  String get displayPriorityDescription => '决定 HDR 与杜比视界内容以何种方式呈现';

  @override
  String get displayPriorityAuto => '自动';

  @override
  String get displayPriorityDolbyVision => '杜比视界优先';

  @override
  String get displayPriorityHdr => 'HDR 优先';

  @override
  String get displayPrioritySdr => 'SDR 优先';

  @override
  String get hdrPassthrough => 'HDR 直通';

  @override
  String get hdrPassthroughDescription => '向系统标记 HDR 输出，需要 D3D11 直通后端';

  @override
  String get hdrPassthroughAuto => '自动';

  @override
  String get on => '开启';

  @override
  String get doviSoftwareDecode => '杜比视界软解修正颜色';

  @override
  String get doviSoftwareDecodeDescription =>
      '无 HDR10 兼容层的纯杜比视界片源优先软解修正颜色；其余保持硬解，可在播放器内切换 HW/SW';

  @override
  String get startFullscreen => '默认全屏播放';

  @override
  String get hideShellDuringPlayback => '播放时隐藏主界面';

  @override
  String get languageAndTracks => '语言与轨道';

  @override
  String get preferredAudioLanguage => '首选音频语言';

  @override
  String get primarySubtitleLanguage => '主字幕语言';

  @override
  String get secondarySubtitles => '启用次字幕';

  @override
  String get secondarySubtitleLanguage => '次字幕语言';

  @override
  String get languageCodeHint => '使用 ISO 语言代码，如 zh、en、jpn';

  @override
  String get versionPreference => '媒体版本匹配规则';

  @override
  String get versionPreferenceDescription => '按优先级填写关键字，用逗号分隔';

  @override
  String get introSkipMode => '跳过片头片尾';

  @override
  String get introSkipModeDescription => '当服务器提供片头/片尾标记，或在播放器内为某部剧设置了范围时的行为';

  @override
  String get introSkipOff => '关闭';

  @override
  String get introSkipShowButton => '显示跳过按钮';

  @override
  String get introSkipAuto => '自动跳过（5 秒倒计时）';

  @override
  String get autoSkipIntro => '自动跳过片头';

  @override
  String get autoSkipIntroDescription => '使用 Emby IntroStart / IntroEnd 标记';

  @override
  String get audioSubtitleAndCache => '音频、字幕与缓存';

  @override
  String get cacheSize => '播放器缓存大小';

  @override
  String get cacheDuration => '播放器缓存时长';

  @override
  String get forceStereo => '强制立体声输出';

  @override
  String get stretchImageSubtitles => '缩放图形字幕';

  @override
  String get subtitleSize => '字幕字号';

  @override
  String get subtitleBorder => '字幕描边';

  @override
  String get subtitleStyle => '字幕样式';

  @override
  String get subtitleStyleDescription => '在播放器内修改的样式会自动同步到这里';

  @override
  String get subtitleFont => '字幕字体';

  @override
  String get subtitleFontHint =>
      '留空使用 mpv 默认字体；填写系统或已导入字体的名称，如 Microsoft YaHei';

  @override
  String get importedFonts => '已导入字体';

  @override
  String get importedFontsDescription => '添加 TTF / OTF 字体文件，播放器的字幕字体列表中也会出现';

  @override
  String importedFontsCount(int count) {
    return '已导入 $count 个字体文件';
  }

  @override
  String get importFont => '导入字体';

  @override
  String get subtitlePosition => '字幕位置';

  @override
  String get subtitleShadowOffset => '字幕阴影';

  @override
  String get subtitleScale => '字幕缩放';

  @override
  String get subtitleBold => '字幕粗体';

  @override
  String get subtitleAssOverride => '覆盖 ASS/SSA 样式';

  @override
  String get subtitleAssOverrideDescription => '是否用上述样式覆盖 ASS 字幕自带的排版';

  @override
  String get assOverrideNo => '否';

  @override
  String get assOverrideYes => '是';

  @override
  String get assOverrideScale => '仅缩放';

  @override
  String get assOverrideForce => '强制';

  @override
  String get assOverrideStrip => '去除样式';

  @override
  String get subtitleColor => '字幕颜色';

  @override
  String get subtitleBorderColor => '描边颜色';

  @override
  String get subtitleShadowColor => '阴影颜色';

  @override
  String get colorHint => '#AARRGGBB';

  @override
  String get secondarySubtitlePosition => '次字幕位置';

  @override
  String get secondarySubtitleAssOverride => '次字幕覆盖 ASS/SSA 样式';

  @override
  String get advanced => '高级';

  @override
  String get customMpvConfig => '自定义 mpv.conf';

  @override
  String get customMpvConfigDescription =>
      '整份注入 mpv；主壳的结构化选项（硬解、渲染、字幕、缓存、代理）优先级更高';

  @override
  String get openInEditor => '在编辑器中打开';

  @override
  String get mpvConfigSaved => '已保存 mpv.conf';

  @override
  String get customMpvOptions => '自定义 mpv 参数';

  @override
  String get customMpvOptionsDescription =>
      '每行一个 key=value；渲染、认证、脚本与事件协议相关参数会被自动拦截';

  @override
  String acceptedOptions(int count) {
    return '将应用 $count 个安全参数';
  }

  @override
  String get seekControls => '跳转与长按操作';

  @override
  String get seekForward => '快进步长';

  @override
  String get seekBackward => '快退步长';

  @override
  String get holdSpeed => '长按倍速播放速率';

  @override
  String get holdSpeedDescription => '长按 → 或鼠标右键时的倍速，松开后恢复';

  @override
  String get httpProxy => 'HTTP 代理';

  @override
  String get httpProxyDescription => '留空表示直连；仅支持 HTTP 代理';

  @override
  String get security => '安全';

  @override
  String get ignoreCertificateWarning => '会同时应用到 API 请求与后续启动的 mpv';

  @override
  String get securityWarning => '安全警告';

  @override
  String get ignoreCertificateConfirm => '忽略证书错误可能暴露账号令牌，仅应在你完全信任的网络中使用。确定继续吗？';

  @override
  String get continueAction => '继续';

  @override
  String get invalidHttpProxy => '请输入有效的 HTTP 代理地址';

  @override
  String get logs => '日志';

  @override
  String get logDirectory => '日志目录';

  @override
  String get openFolder => '打开文件夹';

  @override
  String get playerLogEnabled => '播放器日志';

  @override
  String get playerLogEnabledDescription => '开启后每次播放都会在日志目录写入一份 mpv 调试日志';

  @override
  String get playerLogPrivacyNote => '播放器日志包含隐私数据（媒体地址、访问令牌），分享前请注意。';

  @override
  String get diagnosticLogNote => '每次播放都会在日志目录写入一份精简诊断日志，记录加载与失败原因；访问令牌已自动隐去。';

  @override
  String get playbackFailedHint => '失败原因已写入诊断日志，可在「设置 → 日志」中查看。';

  @override
  String get aboutDescription =>
      '面向 Windows 的多服务器 Emby 客户端，使用 Flutter 桌面外壳与 Qt / libmpv 原生播放器。';

  @override
  String get details => '详情';

  @override
  String get noLibraries => '没有可用的媒体库';

  @override
  String get selectLibrary => '选择媒体库';

  @override
  String get genres => '类型';

  @override
  String get tags => '标签';

  @override
  String get folders => '文件夹';

  @override
  String get rating => '评分';

  @override
  String get filter => '筛选';

  @override
  String get playbackStatus => '播放状态';

  @override
  String get any => '任意';

  @override
  String get notPlayed => '未播放';

  @override
  String get mediaType => '媒体类型';

  @override
  String get year => '年份';

  @override
  String get studioFilter => '工作室';

  @override
  String get officialRating => '官方评级';

  @override
  String get dateAdded => '加入日期';

  @override
  String get titleSort => '标题';

  @override
  String get imdbRating => 'IMDb 评分';

  @override
  String get criticRating => '影评人评分';

  @override
  String get productionYear => '出品年份';

  @override
  String get premiereDate => '首映日期';

  @override
  String get datePlayed => '播放日期';

  @override
  String get playbackDuration => '播放时长';

  @override
  String get gridDensity => '网格密度';

  @override
  String get backToCategories => '返回分类';

  @override
  String get overview => '剧情简介';

  @override
  String get cast => '演职人员';

  @override
  String get favorite => '收藏';

  @override
  String get unfavorite => '取消收藏';

  @override
  String get played => '已观看';

  @override
  String get unplayed => '未观看';

  @override
  String get versions => '媒体版本';

  @override
  String get audioTrack => '音轨';

  @override
  String get subtitleTrack => '主字幕';

  @override
  String get secondarySubtitle => '次字幕';

  @override
  String get chapters => '章节';

  @override
  String get similar => '相似内容';

  @override
  String get studios => '制作公司';

  @override
  String get externalLinks => '外部链接';

  @override
  String get mediaInfo => '媒体信息';

  @override
  String get selectVersion => '选择版本';

  @override
  String get selectTrack => '选择轨道';

  @override
  String get noPlayback => '暂无可播放版本';

  @override
  String get offlineWrites => '服务器离线时不能修改收藏或观看状态';

  @override
  String get chapterPlay => '从此处播放';

  @override
  String get bitrate => '码率';

  @override
  String get fileSize => '文件大小';

  @override
  String get resolution => '分辨率';

  @override
  String get sourceName => '版本名称';

  @override
  String get refreshDetails => '刷新详情';

  @override
  String get off => '关闭';

  @override
  String get seriesOverview => '剧集概览';

  @override
  String get seasons => '季';

  @override
  String seasonCount(int count) {
    return '$count 季';
  }

  @override
  String get backToOverview => '返回剧集概览';

  @override
  String get continueSeries => '继续观看';

  @override
  String get noEpisodes => '这一季还没有单集';

  @override
  String episodeCount(int count) {
    return '$count 集';
  }

  @override
  String runtimeHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String runtimeMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String runtimeSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String get trakt => 'Trakt';

  @override
  String get traktSync => 'Trakt 同步';

  @override
  String get traktSyncDescription => '将标记为已观看状态同步至 Trakt';

  @override
  String get traktClientId => '客户端 ID';

  @override
  String get traktCredentialsDescription =>
      '在 trakt.tv/oauth/applications 创建的应用凭据';

  @override
  String get traktWatchedThreshold => '已观看阈值';

  @override
  String get traktWatchedThresholdDescription => '播放超过该百分比才视为已观看并同步';

  @override
  String traktSignedInAs(String username) {
    return '已登录：$username';
  }

  @override
  String get traktNotSignedIn => '未登录';

  @override
  String get traktSignIn => '点击登录 Trakt 账号';

  @override
  String get traktSignOut => '登出 Trakt';

  @override
  String get traktSignOutConfirm => '确定要注销 Trakt 吗';

  @override
  String get traktLoginTitle => '登录 Trakt';

  @override
  String traktLoginInstructions(String url, String code) {
    return '请在浏览器打开 $url 并输入代码 $code';
  }

  @override
  String get traktOpenBrowser => '打开 Trakt 授权页';

  @override
  String get traktWaitingForApproval => '等待授权…';

  @override
  String get traktLoginFailed => 'Trakt 登录失败';

  @override
  String get traktLoginExpired => '授权码已过期，请重新登录';

  @override
  String get traktLoginDenied => '已取消授权';

  @override
  String get traktSignedIn => '已登录 Trakt';

  @override
  String get traktSignedOut => '已登出 Trakt';

  @override
  String get traktNeedsCredentials => '请先填写客户端 ID';

  @override
  String get traktSyncNotEnabled => 'Trakt 同步未开启';

  @override
  String get directLinkPlayback => '直链播放';

  @override
  String get diskCache => '已缓存的视频将存入磁盘';

  @override
  String get diskCacheDescription => '开启后播放器把缓冲数据写入磁盘目录，占用磁盘空间换取更少重新缓冲';

  @override
  String get maxDiskCacheSize => '最大磁盘缓存大小';

  @override
  String get clearDiskCache => '清空磁盘缓存';

  @override
  String get diskCacheCleared => '磁盘缓存已清空';

  @override
  String get clearDiskCacheDescription => '删除磁盘缓存目录里的缓存文件';

  @override
  String get strmDirectLinkPlay => 'strm 直链播放';

  @override
  String get strmDirectLinkPlayDescription =>
      '开启后当 strm 文件可获取直链地址时进行直链播放；部分服务器不兼容，仅在需要时开启';

  @override
  String get tvChannelDirectLinkPlay => '电视直播直链播放';

  @override
  String get tvChannelDirectLinkPlayDescription => '开启后当播放电视直播时通过直链播放';

  @override
  String get useHttp2 => '使用 HTTP/2 协议';

  @override
  String get useHttp2Description =>
      '开启后播放器用 HTTP/2 与服务器通信（媒体流本身仍由 mpv 以 HTTP/1.1 拉取）';

  @override
  String get liveTv => '电视直播';

  @override
  String get liveTvChannel => '直播频道';

  @override
  String get sortServers => '排序服务器';

  @override
  String get sortServersHint => '拖动左侧手柄调整顺序，改动会立即保存';

  @override
  String chapterNumber(int number) {
    return '章节 $number';
  }

  @override
  String get viewAll => '查看全部';

  @override
  String get viewMore => '更多';

  @override
  String get errorTitle => '出了点问题';

  @override
  String get errorGeneric => '没能载入内容，请重试';

  @override
  String get errorDetails => '技术详情';

  @override
  String get emptyAddServer => '添加服务器';

  @override
  String get emptyClearFilters => '清除筛选';

  @override
  String get nowPlaying => '正在播放';

  @override
  String get selectedItem => '已选';

  @override
  String get settingsSearchHint => '搜索设置…';

  @override
  String get settingsGroupPlayback => '播放与渲染';

  @override
  String get settingsGroupSubtitles => '字幕与弹幕';

  @override
  String get settingsGroupAdvanced => '高级';

  @override
  String get settingsGroupGeneral => '常规';

  @override
  String get showAllSettings => '显示全部';

  @override
  String get collapseSection => '收起';

  @override
  String get expandSection => '展开';

  @override
  String get shortcutSearch => '搜索';

  @override
  String get shortcutRefresh => '刷新';

  @override
  String get shortcutPlayPause => '播放或暂停';

  @override
  String get shortcutToggleSidebar => '切换侧栏';

  @override
  String get shortcutsTitle => '快捷键';

  @override
  String get loginFailed => '登录失败';

  @override
  String get connectToServer => '连接到你的 Emby 服务器';

  @override
  String get enterValidServerAddress => '请输入有效的服务器地址';

  @override
  String get enterUsername => '请输入用户名';

  @override
  String get recentlyUsed => '最近使用';

  @override
  String get connectAction => '连接';

  @override
  String get confirmClearTitle => '清除本剧设置？';

  @override
  String get confirmClearBody => '这项操作无法撤销。';

  @override
  String get confirmAction => '确定';

  @override
  String get undo => '撤销';

  @override
  String get aboutFontCredit =>
      '界面字体使用 MiSans 可变字体，版权 © 小米科技有限责任公司所有；本软件未改编字体文件。';

  @override
  String get aboutFontLicenseLink => '查看 MiSans 字体知识产权许可协议（官网）';
}
