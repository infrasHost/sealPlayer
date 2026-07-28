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
  String get theme => '主题';

  @override
  String get closeToTray => '关闭时最小化到托盘';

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
  String get showHero => '首页 Hero';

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
  String get advanced => '高级';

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
  String get holdSpeed => '长按右键倍速';

  @override
  String get holdSpeedDescription => '松开后恢复正常速度';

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
  String chapterNumber(int number) {
    return '章节 $number';
  }
}
