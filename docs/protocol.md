# sealPlayer IPC 协议契约

主壳 (Flutter/Dart) 与播放器子进程 (Qt6+libmpv/C++) 之间的通信契约。两端实现必须严格遵守本文档。

版本: v4

---

## 1. 进程启动

主壳以 `Process.start` 拉起播放器子进程,**不带任何负载命令行参数**;启动载荷仅经
**继承的 stdin 匿名管道**传递一帧明文 JSON:

```
[uint32 LE 长度 N][N 字节 UTF-8 明文 JSON]     1 <= N <= 8 * 1024 * 1024
```

- 主壳把 `StartupPayload` 序列化为 UTF-8 JSON,在前面拼 4 字节小端长度,一次性写入子进程 stdin,
  随后 `flush()` + `close()` 关闭写端;子进程按长度读满这一帧即继续,**不读 EOF、不等待父进程退出**。
- 子进程在读取**之前**把 stdin 切到二进制模式 (Windows `_setmode(_fileno(stdin), _O_BINARY)`);
  否则 Windows 文本模式会把 `0x1A` (`^Z`) 当 EOF、翻译 CRLF,把帧截断。
- `accessToken` / `api_key` 等凭据不再落盘、不再出现在命令行,仅经匿名管道传递。
- `--danmakuFile <弹幕XML>` 仍为可选 CLI:启动时预载一个 dandanplay 格式的弹幕 XML (主壳不传时
  弹幕仍可在播放器内搜索/匹配/打开本地文件)。`--help` / `--version` 由 `QCommandLineParser` 在
  读 stdin 之前处理,不会触发握手。
- 缺帧 / stdin 提前关闭 / 长度头短读 / 帧体短读 / 长度越界 (0 或 > 8 MiB) / JSON 非法 /
  `playerConfig`、`playbackData` 校验失败 / `deviceId` 为空:子进程向 stderr 打印原因并以
  **退出码 2** 退出 (见 `docs/troubleshooting.md`)。

---

## 2. 启动帧（明文 JSON）

启动握手经继承的 stdin 匿名管道传**一帧**明文 JSON,格式:

```
[uint32 小端长度 N][N 字节 UTF-8 JSON]     1 <= N <= 8 * 1024 * 1024
```

- 长度头 4 字节小端无符号整数;帧体恰好 N 字节;整帧 = 4 + N 字节。
- 主壳写完即 `flush()` + `close()` 写端;子进程循环 `fread` 读满 4 字节头、校验长度上限、
  再循环读满 N 字节帧体,不多读一个字节、不 close stdin。
- 帧体必须是合法 UTF-8、顶层为 JSON object、且含 `playerConfig` / `playbackData` 两个对象;
  短读 / 长度越界 (0 或 > 8 MiB) / 长度与实长不符 / JSON 非法 → stderr 原因 + 退出码 2。

### 2.3 明文负载结构

此 JSON 即帧体。相对 v3: `accessToken` 不再落盘、不再出现在命令行,仅经匿名管道传递;
`playerConfig.deviceId` 现为普通负载字段 (播放器仍用作 Emby DeviceId),**不再有解密交叉校验**,
仅在 `loadStartupDataFromStdin()` 内做非空检查。业务字段校验由 `StartupData::parse` 负责。

```json
{
  "playerConfig": {
    "embyServerUrl": "https://emby.example.com:8096",
    "embyUserId": "<user guid>",
    "accessToken": "<access token>",
    "deviceId": "<稳定唯一设备ID>",
    "deviceProfile": { /* Emby DeviceProfile — 与主壳发起 PlaybackInfo 时使用的同一对象 */ },
    "serverRoutes": [ {"id": "", "name": "", "url": "https://emby.example.com:8096"},
                      {"id": "lan", "name": "LAN", "url": "http://192.168.1.10:8096"} ],
    "selectedRouteId": ""
  },
  "playbackData": {
    "ItemId": "<item guid>",
    "MediaSourceId": "<media source id>",
    "MediaSources": [ /* MediaSourceInfo[] — 来自 PlaybackInfo 响应 */ ],
    "PlaySessionId": "<play session id>",
    "StartPositionTicks": 0,
    "PrimaryImageItemId": "<item guid, 可选>",
    "ParentBackdropItemId": "<item guid, 可选>",
    "Title": "<显示标题, 可选>",
    "Item": { /* BaseItemDto — 正在播放的条目 (章节、剧集信息、UserData), 可选 */ },
    "Episodes": [ /* BaseItemDto[] — 同季剧集, 仅剧集类型, 可选 */ ]
  },
  "playbackOptions": {
    "hardwareDecode": "auto-safe",
    "rendererPreset": "balanced",
    "startFullscreen": false,
    "seekForwardSeconds": 10,
    "seekBackwardSeconds": 10,
    "holdSpeed": 2.0,
    "cacheMegabytes": 150,
    "cacheSeconds": 30,
    "diskCacheEnabled": false,
    "diskCacheMegabytes": 512,
    "diskCacheDirectory": "C:/Users/me/AppData/Roaming/sealPlayer/cache",
    "strmDirectLinkPlay": false,
    "tvChannelDirectLinkPlay": false,
    "forceStereo": false,
    "stretchImageSubtitles": false,
    "subtitleFontSize": 40,
    "subtitleBorderSize": 2,
    "preferredAudioLanguage": "",
    "preferredSubtitleLanguage": "zh",
    "initialAudioStreamIndex": 2,
    "initialSubtitleStreamIndex": 4,
    "initialSecondarySubtitleStreamIndex": 5,
    "autoSkipIntro": true,
    "introSkipMode": "showButton",
    "introStartSeconds": 60.0,
    "introEndSeconds": 120.0,
    "subtitleFont": "", "subtitlePosition": 100, "subtitleShadowOffset": 0,
    "subtitleScale": 1.0, "subtitleBold": false, "subtitleAssOverride": "force",
    "subtitleColor": "#FFFFFFFF", "subtitleBorderColor": "#FF000000", "subtitleShadowColor": "#80000000",
    "secondarySubtitlePosition": 0, "secondarySubtitleAssOverride": "force",
    "volume": 100,
    "volumeMax": 150,
    "windowGeometry": {"x": 100, "y": 80, "width": 1280, "height": 720, "maximized": false},
    "accentColor": "#FF0078D4",
    "subFontsDir": "C:/Users/me/AppData/Roaming/sealPlayer/fonts",
    "mpvLogEnabled": false,
    "logDir": "C:/Users/me/AppData/Roaming/sealPlayer/logs/player",
    "httpProxy": "",
    "ignoreCertificateErrors": false,
    "http2": true,
    "language": "zh_CN",
    "extraMpvOptions": {
      "volume-max": "130"
    },
    "onlineSubtitles": {
      "openSubtitlesApiKey": "",
      "assrtToken": ""
    }
  }
}
```

- `playerConfig` 用 camelCase (自定义)。`deviceProfile` 供播放器自行发起 PlaybackInfo
  (换集 / 换版本 / 换线路) 时使用; 缺失时播放器只发送 `UserId` + `IsPlayback`。两端共用主壳下发的这一个对象, 播放器不再自行维护能力清单。
- `playerConfig.serverRoutes` / `selectedRouteId` (可选): 同一服务器的全部地址 (主地址 id 为 `""`,
  排第一) 与 `embyServerUrl` 对应的 id。只有一条地址时主壳不下发。播放器右键菜单提供
  "服务器线路" 子菜单; 切换时把 API / 流 / 字幕 / 图片 URL 全部改到新地址, 用当前
  `MediaSourceId` + 当前位置重新 PlaybackInfo (等同参考 `switchRouting`), 依次发
  `route-changed` 与 `item-changed` (新的 PlaySessionId)。
- `playbackData` 内的字段沿用 Emby 的 PascalCase,直接透传 PlaybackInfo 结果,减少转换。
- `playbackData.Episodes`: 主壳在播放剧集时附带当前季的剧集列表 (`/Shows/{SeriesId}/Episodes`
  的 Items 原样透传)。播放器启动后会再按 `SeriesId` 拉取整部剧的列表替换之 (跨季连播);
  拉取失败则沿用 payload 里的列表。
- `playbackOptions` 使用 camelCase；旧负载缺少此对象时播放器采用本文默认值。
- 播放器的 `X-Emby-Token` 请求头只发给 Emby 服务器本身：直链（`.strm`、电视直播）可能指向
  第三方 CDN / 调谐器，这类地址不带令牌（媒体 URL 自带的 `api_key` 仍然照常使用）。
- 电视直播 (`playbackData.Item.Type == "TvChannel"`): 主壳用
  `POST /Items/{Id}/PlaybackInfo` (`AutoOpenLiveStream=true`) 让服务器打开直播流，
  负载里只带这一个媒体源。播放器据 `tvChannelDirectLinkPlay` 决定走直链还是服务器端；
  直播没有剧集列表，`playbackData.Episodes` 为空。**直播是「永不转码」的唯一例外**：
  这类流由服务端提供，其 PlaybackInfo 仍显式发送 `EnableTranscoding=true`（见 §5.1）。
- Ticks 单位: 100 纳秒 (秒 × 10,000,000),与 Emby 一致。

### 2.4 `playbackOptions` 约束

| 字段 | 类型 / 允许值 | 默认值 | 说明 |
|---|---|---|---|
| `hardwareDecode` | `auto-safe` / `auto-copy-safe` / `d3d11va-copy` / `no` | `auto-safe` | 安全硬解预设 |
| `rendererPreset` | `balanced` / `quality` / `compatibility` | `balanced` | 映射为受控的缩放、色度缩放和去色带选项；**同时决定视频输出**：`balanced` / `quality` 为原生模式（`vo=gpu-next` + `gpu-context=d3d11`，画到 `wid` 原生子窗口，Qt 场景图用 Direct3D 11，处理杜比视界 P5 / P7 FEL）；`compatibility` 保留旧 OpenGL 渲染 API（`vo=libmpv`）。见 §5.2 |
| `displayPriority` | `auto` / `dovi` / `hdr` / `sdr` | `auto` | 显示优先级：播放器按视频流动态范围 (Emby `VideoRange`/`VideoType`/`Profile`/`DvProfile`/`ExtendedVideo*`) 决定目标色彩空间 (`target-prim` / `target-trc`)：`auto` 交给 mpv 按显示器能力自适应，`dovi` 让杜比视界/HDR 内容按 HDR 输出而 SDR 内容保持 SDR，`hdr` 一律按 HDR (bt.2020 + PQ) 输出，`sdr` 一律按 SDR (bt.709 + gamma 2.2) 输出 |
| `hdrPassthrough` | `auto` / `on` / `off` | `auto` | 映射 mpv `target-colorspace-hint` (HDR 直通元数据)；只有 D3D11 / winvk / Wayland 后端能真正交给显示器 |
| `doviSoftwareDecode` | bool | `true` | **仅在 `compatibility` 渲染模式生效**（gpu-next 自行应用 RPU，软硬解颜色一致，已实测 P5）。**仅**对「无 HDR10 兼容层的纯杜比视界」(Profile 5 / `dvhe.05`) 默认改用软解 (`hwdec=no`)，让 ffmpeg 应用 RPU 元数据修正颜色；带 HDR10 兼容层的 DV (Profile 7/8，常见 WEB-DL)、HDR10、SDR 一律保持 `hardwareDecode`。播放器控制栏的 HW/SW 按钮可在会话内随时覆盖，且选择跨集/版本保留；详见 §5.2 |
| `startFullscreen` | bool | `false` | 播放器窗口启动后全屏 |
| `seekForwardSeconds` / `seekBackwardSeconds` | 1–300 | `10` | 快进 / 快退步长 |
| `holdSpeed` | 1.0–8.0 | `2.0` | 右键长按倍速，松开恢复 |
| `cacheMegabytes` | 0–4096 | `150` | 0 表示关闭 mpv 缓存 |
| `cacheSeconds` | 0–3600 | `30` | 缓存时长 |
| `diskCacheEnabled` | bool | `false` | 映射 mpv `cache-on-disk=yes`：把解复用缓存写入磁盘而不是内存 (参考: 已缓存的视频将存入磁盘) |
| `diskCacheMegabytes` | 0–65536 | `512` | 磁盘缓存上限 (MiB)；开启磁盘缓存时它取代 `cacheMegabytes` 成为 `demuxer-max-bytes` |
| `diskCacheDirectory` | 目录路径 | 无 | 磁盘缓存目录 → mpv `demuxer-cache-dir`；主壳在设置里用它统计占用并“清空磁盘缓存”。播放器固定用 `demuxer-cache-unlink-files=whendone`（缓存文件播放期间保持打开，Windows 上无法提前删除） |
| `strmDirectLinkPlay` | bool | `false` | `.strm` 条目是否走直链 (参考: strm直链播放)。开启时播放服务器给出的 `DirectStreamUrl`；关闭时由服务器代理 (`/Videos/{Id}/stream`)。部分服务器不兼容，仅在需要时开启 |
| `tvChannelDirectLinkPlay` | bool | `false` | 电视直播是否走直链 (参考: 电视直播直链播放)。开启时播放频道的 `DirectStreamUrl`；关闭时走服务器端 (`/LiveTv/LiveStreamFiles/{LiveStreamId}/stream.{container}`，无 LiveStreamId 时用 `/LiveTv/Channels/{Id}/stream`) |
| `forceStereo` | bool | `false` | 设为 `audio-channels=stereo` |
| `stretchImageSubtitles` | bool | `false` | 图形字幕缩放到画面 |
| `subtitleFontSize` | 20–100 | `40` | mpv 字幕字号 |
| `subtitleBorderSize` | 0–12 | `2` | mpv 字幕描边 |
| `preferredAudioLanguage` / `preferredSubtitleLanguage` | ISO 语言代码字符串 | 空 / `zh` | 映射 `alang` / `slang` |
| `initialAudioStreamIndex` | Emby stream index 或 null | 媒体源默认音轨 | 初始音轨 |
| `initialSubtitleStreamIndex` | Emby stream index 或 null | 关闭 | 主字幕 |
| `initialSecondarySubtitleStreamIndex` | Emby stream index 或 null | 关闭 | 次字幕；与主字幕独立 |
| `autoSkipIntro` | bool | `false` | 旧字段 (v2)；`introSkipMode` 缺失时 `true` 等价于 `autoSkip` |
| `introSkipMode` | `off` / `showButton` / `autoSkip` | `showButton` | 片头/片尾范围已知时的行为：不处理 / 显示"跳过"按钮 / 5 秒倒计时自动跳过。范围来自 `Item.Chapters` 的 `IntroStart` / `IntroEnd` / `CreditsStart` 标记，或播放器内按剧保存的手动设置 (`%AppData%/sealPlayer/skip_intro_outro.ini`，手动设置优先) |
| `introStartSeconds` / `introEndSeconds` | double 或 null | 无 | 旧字段 (v2)；`Item` 缺失时折算为章节标记 |
| `subtitleFont` | 字体族名或空 | 空 | `sub-font` |
| `subtitlePosition` / `secondarySubtitlePosition` | 0–150 | `100` / `0` | `sub-pos` / `secondary-sub-pos` |
| `subtitleShadowOffset` | 0–20 | `0` | `sub-shadow-offset` |
| `subtitleScale` | 0.1–3.0 | `1.0` | `sub-scale` |
| `subtitleBold` | bool | `false` | `sub-bold` |
| `subtitleAssOverride` / `secondarySubtitleAssOverride` | `no` / `yes` / `scale` / `force` / `strip` | `force` | `sub-ass-override` / `secondary-sub-ass-override` |
| `subtitleColor` / `subtitleBorderColor` / `subtitleShadowColor` | `#AARRGGBB` | 白 / 黑 / 半透明黑 | `sub-color` / `sub-border-color` / `sub-shadow-color` (播放器转成 mpv 的 `#RRGGBBAA`) |
| `volume` | 0–volumeMax | `100` | 初始音量 |
| `volumeMax` | 100–200 | `150` | `volume-max`；`extraMpvOptions` 里的 `volume-max` 优先 |
| `windowGeometry` | 对象或缺失 | 无 | 上次窗口位置/尺寸/最大化；不在任何屏幕上时忽略 |
| `accentColor` | `#AARRGGBB` / `#RRGGBB` | 无 (FluentUI Blue) | 主壳当前主题色，播放器用 `FluColors.createAccentColor` 生成整套强调色 |
| `subFontsDir` | 目录路径 | 无 | 主壳导入的字幕字体目录 → mpv `sub-fonts-dir`；播放器同时把其中的 ttf/otf/ttc 注册到 QFontDatabase，供字幕样式面板的字体列表选择 |
| `mpvLogEnabled` | bool | `false` | `false` → `msg-level=all=warn`；`true` → `all=debug` 并写 `log-file` |
| `logDir` | 目录路径 | 无 | 配合 `mpvLogEnabled`：每次启动写 `<logDir>/yy-MM-dd_HH-mm-ss.log`（目录自动创建）；缺失时只提升日志级别。主壳另在同一目录**无条件**写 `<logDir>/diagnostic_<时间戳>.log`（见 §3.3） |
| `preferredVersions` | 逗号分隔关键字 | 空 | 播放器换集时按 MediaSource 的 Name/Path 选版本, 与主壳规则一致 |
| `httpProxy` | 空或 HTTP URL | 空 | 仅 HTTP 代理 (播放器自身的 Emby 请求也走此代理) |
| `ignoreCertificateErrors` | bool | `false` | 映射 `tls-verify=no`；主壳必须先显示安全警告 |
| `http2` | bool | `true` | 允许播放器自己的 Emby 请求使用 HTTP/2 (参考: 使用HTTP/2协议)。只影响播放器的 API 请求；媒体流由 mpv 拉取，FFmpeg 的 HTTP 协议没有 HTTP/2 选项且本构建未链接 libcurl，因此流本身仍是 HTTP/1.1 |
| `language` | `zh_CN` / `en_US` / 系统区域名 | 系统 | 选择 Qt 翻译资源 |
| `extraMpvOptions` | JSON object | `{}` | 已在 Flutter 过滤，播放器仍会二次拦截 |
| `mpvConfig` | 目录路径 | 无 | 用户自定义 `mpv.conf` 的绝对路径（参考: 自定义 mpv.conf — 整份注入）。播放器在 `mpv_initialize()` 之前用 mpv 的 `include` 加载该文件；文件不存在时忽略。配置文件里的选项优先级低于主壳的结构化选项（经 libmpv API 以命令行优先级设置），`vo=libmpv` 渲染协议仍不可覆盖 |
| `onlineSubtitles` | `{openSubtitlesApiKey, assrtToken}` | 均为空 | 播放器内「在线搜索字幕」的凭据：OpenSubtitles REST v1 (`Api-Key` 头) 与 ASSRT (`Authorization: Bearer`)；为空时对应提供方在播放器内提示未配置。下载的字幕写入 `%TEMP%/sealPlayer/subtitles/` 后以 `sub-add` 挂载，提供方/语言选择持久化在播放器 `online_subtitles.ini` |

`vo=libmpv` 是不可变协议设置。自定义参数不得覆盖结构化的渲染、硬解、缓存、字幕、语言、代理或证书选项，也不得设置认证 header、Cookie、脚本/配置注入、IPC、输入命令或日志文件。非法键和值会被播放器静默忽略。

### 2.5 播放器主题：恒暗（设计决策）

主壳支持 `system` / `dark` / `light` 三态，**播放器窗口固定为暗色**。这是有意的产品取舍，不是待补齐的功能：

- 播放是暗场场景。顶栏与控制栏的渐变遮罩、侧滑面板、音量/倍速胶囊、字幕与弹幕都按暗场调校；浅色面板叠在视频画面上会破坏沉浸感，也让字幕与画面边界的对比失衡。
- 因此 `playbackOptions` **不携带** `themeMode` 字段，主壳也不下发亮度。两端只联动 `accentColor` 与 `language`。
- 主壳处于浅色主题时启动播放器，出现「浅色浏览 → 暗色播放」的切换属**预期行为**。若要缓解，只能在过渡动效或说明文案上处理，不应改成跟随主壳主题。
- `player/qml/Main.qml` 启动时设置 `FluTheme.darkMode = FluThemeType.Dark` 与 `windowAgent.setWindowAttribute("dark-mode", true)`；QML 中不再保留 `FluTheme.dark ? A : B` 的恒不可达浅色分支。面板圆角、间距与面板色统一由 `player/qml/DesignTokens.qml` 提供，与主壳 `SealRadius` / `SealSpace` 对齐。
- **启动时序**：`Main.qml` 根 `Window` 以 `visible: false` 创建，在 `Component.onCompleted` 内先完成 `windowAgent.setup()`（无边框接管）、`dark-mode`、标题栏注册、窗口位置/尺寸与全屏恢复，再用 `Qt.callLater` 于下一事件循环迭代置 `visible = true`。`color: "black"` 作为场景图清屏色，首帧即为不透明黑。若窗口在 QML 加载完成时就显示，`setup()` 改 window flags 触发 Qt 重建 HWND 会短暂露出原生标题栏与未绘制的白色客户区。
- 若未来推翻此决策，需同步修改本节（新增字段）、`player/qml/Main.qml` 与各面板颜色分支，以及项目级设计上下文。

---

## 3. 事件回传 (Player → Shell, via stdout)

播放器子进程由 **C++ `ShellReporter`**（`player/src/shell_reporter.*`）在 GUI 线程**单一写者**向 stdout 逐行输出事件。早期版本靠注入 mpv 的 Lua 脚本产生原始事件、另有 C++ 内的编码器与一处手拼 JSON 共三处写者；现已全部收口：编码是 `playback_contract.cpp` 的纯函数 `*EventLine()`，`ShellReporter` 只负责 `fwrite`+`fflush`、节流与写出顺序。

- **单写者**：mpv 事件经 `mpv_set_wakeup_callback` → `QueuedConnection` 回到 GUI 线程，与业务事件同线程写 stdout，不再有 mpv 线程 / GUI 线程无锁共写一个 FD 的隐患。
- **写出顺序**：写任何非 `time-pos` 事件前先补发待发的 `time-pos`（`emitLine()` 前置 flush），析构也补发。否则 `end-file` 会先于更早采样的位置到达主壳，`PositionTicks` / `Stopped` 时序倒挂。
- **`time-pos` 节流 100ms（≤10Hz）**：窗口内只保留最新值，窗口关闭后的下一个 `time-pos`、任何其它事件或析构时补发。这是**播放器 → 主壳**的 stdout 行率，与 §4 的「主壳 → Emby Progress ~10s」是两层独立节流。

### 3.1 行格式

```
HILLS_MPV_EVENT:<单行紧凑 JSON>\n
```

- 前缀固定为 `HILLS_MPV_EVENT:` (沿用参考实现,便于对拍)，由 `wrapEvent()` 统一拼装紧凑 JSON 与 `'\n'`。
- 前缀之后是一行 JSON,含 `event` 字段标识类型。
- 主壳按行读取 stdout,匹配前缀的行才解析;其余 stdout 行 (mpv 日志等) 忽略或转调试日志。
- 可选字段用「不插入该 key」表示（对齐原 Lua `utils.format_json` 对 nil 的省略），不写 `null`/`-1` 占位。

### 3.2 事件类型

| event | 触发时机 | 字段 |
|---|---|---|
| `start-file` | 开始加载文件 | `playlist_entry_id`, `playlist_pos` |
| `file-loaded` | 文件加载完成 | `playlist_pos`, `time_pos`, `media_title`, `path` |
| `seek` | 用户跳转 | `playlist_pos`, `time_pos` |
| `end-file` | 文件结束 | `playlist_entry_id`, `playlist_pos`, `reason`, `error` (mpv 提供的可读错误，可缺), `time_pos` |
| `time-pos` | 播放位置变化 (观察属性) | `playlist_pos`, `time_pos` |
| `pause` | 暂停状态变化 | `playlist_pos`, `paused` (bool) |
| `speed` | 倍速变化 | `playlist_pos`, `speed` |
| `audio-track` | 音轨切换完成 | `emby_index` (Emby stream index) |
| `subtitle-track` | 主字幕切换完成 | `emby_index`；`-1` 表示关闭 |
| `secondary-subtitle-track` | 次字幕切换完成 | `emby_index`；`-1` 表示关闭 |
| `item-changed` | 播放器**自行**切到另一条目 (上/下一集、列表点选、播完自动连播) 并即将 `loadfile` | `item_id`, `media_source_id`, `play_session_id`, `play_method`, `run_time_ticks`, `audio_index`, `subtitle_index` |
| `settings-changed` | 用户在播放器内改了需要持久化的设置 (字幕样式面板关闭时、音量变化后 ~0.8s) | `settings`: `playbackOptions` 子集 (`subtitleFontSize`, `subtitleBorderSize`, `subtitle*`, `secondarySubtitle*`, `volume`) |
| `window-changed` | 窗口移动/缩放/最大化后 ~0.6s (全屏、最小化时不发) | `x`, `y`, `width`, `height`, `maximized` |
| `route-changed` | 用户在播放器内切换服务器线路 (紧接着会有 `item-changed`) | `route_id`, `url` |
| `playback-error` | 加载/URL/解码失败，或每次 `loadfile` 的基线快照 (见 §3.3) | `stage`, `code`, `message`, `url`, `video`, `display_kind`, `hwdec`, … |

`playlist_pos` 有**两套优先级**（复刻原 Lua）：`start-file` / `end-file` 用 `playlist-playing-pos` 优先、取不到才回退；其余五类原始事件用 `playlist-pos`（要求 ≥0）优先、`playlist-playing-pos` 回退、最终 `-1`。纯函数 `playlistPosForBoundary()` / `playlistPosForEvent()` 定义该规则并有契约测试。`playlist_entry_id` 无效时整键省略。

主壳把 `settings-changed` 合并进 PlayerPreferences，`window-changed` 存为 `windowGeometry`，下次启动原样下发；
收到 `route-changed` 后把该服务器会话切到同一线路 (重建 EmbyClient)，之后的浏览与上报走同一地址。

`item-changed` 由 `ShellReporter` 输出，其 `play_session_id` 来自播放器自己向
`POST /Items/{Id}/PlaybackInfo` 拿到的新会话。它**先于**旧文件的 `end-file` 发出，主壳收到后应:
1. 对旧 reporter 立即发 `Stopped` (用最后已知位置) 并弃用；
2. 用事件字段新建 reporter；新 reporter 在收到自己的 `file-loaded` 之前**忽略** `end-file`
   (那是旧文件的)。

播放到文件末尾时的行为 (沿用参考实现): 列表中有下一集 → 自动切换；没有 → 播放器退出 (exit 0)。
若在已知时长 90% 之前就收到 EOF，视为网络中断，按当前位置重新加载，最多 5 次后以 exit 4 退出。

`end-file` 的 `reason` 是**字符串**，取 mpv 语义: `eof` (正常播完) / `stop` (手动停止) / `quit` / `error` / `redirect` / 未知 `unknown`。C API 给的是 `mpv_end_file_reason` 整数枚举（0/2/3/4/5），由 `endFileReasonString()` 映射；**不可**直接写整数——主壳 `_asString` 解析、`playback_reporter.dart` 判 `reason == 'error'`，写成数字会让失败停止静默失效。`error` 同理是 `mpv_error_string()` 的**字符串**，仅非 0 时出现。

`time_pos` 单位为秒 (double)。主壳换算 ticks 时 `PositionTicks = round(time_pos * 1e7)`。

### 3.3 诊断与失败上报 (`playback-error`)

播放器卡在「正在加载／正在缓冲」而进程不退出时，主壳的 stderr 尾部缓冲 (200 行) 永远不会交付，用户也看不到任何原因。`playback-error` 与默认诊断日志专门解决这一点：

- **事件来源**：包括 `playback-error` 在内的全部 15 类事件都经 `ShellReporter` 单一写者输出（`playback-error` 由 `PlaybackSession` 组装并调用 `reportPlaybackError()`）；`end-file.error` 由 `mpv_error_string()` 在 `MpvPlayer` 内生成后交给编码器。同一 stdout 串行写，主壳仍是单消费者（`Queue` + drain，**不得 `pause()`**）。
- **触发点**：URL 构造失败 / PlaybackInfo 失败 / 无可直连源；每次 `loadfile` 前的 `load_started` 基线快照；每次异常 `end-file`；重试 5 次后放弃；以及 15 秒加载看门狗（若当时 `paused-for-cache` 为真记为 `buffer_timeout`；**只在播放尚未开始时**触发）；播放开始后再次 `paused-for-cache` 持续 15 秒记为 `stall_timeout`（文案带卡住的时间点，缓冲结束即清提示）。`load_started` 是基线快照而非失败，主壳以 `[load-started]` 前缀落盘，不进入失败提示。看门狗与失败事件**只上报与提示**：不重新加载、不退出、不改任何 mpv 选项；迟到的 `file-loaded` 会清空提示。
- **字段**（snake_case，缺失字段省略）：

| 字段 | 说明 |
|---|---|
| `stage` | `url-build` / `playback-info` / `load` / `buffer` / `end-file` |
| `code` | `no_direct_source` / `url_build_failed` / `playback_info_failed` / `load_started` / `load_timeout` / `buffer_timeout` / `stall_timeout` / `end_file_error` / `end_file_eof_early` / `load_failed_giveup` |
| `reason` / `mpv_error` | mpv end-file 语义与错误码 |
| `message` | 已脱敏、可直接展示的中文原因 |
| `attempt` / `max_attempts` / `elapsed_ms` | 重试序号与自本次 `loadfile` 起的耗时 |
| `url` / `url_host` / `url_path` / `url_query_keys` / `static` | 脱敏 URL 及非秘密摘要，用来区分 `Static=true` 原始文件与 `DirectStreamUrl` 直链 |
| `container` / `media_source_id` / `item_id` / `play_method` | 直连上下文 |
| `display_kind` / `dovi_software_decode` / `hwdec` | 渲染策略与**实际生效**的解码器（含播放器内 HW/SW 覆盖）；`dovi_software_decode` 是用户设置原值，只在 `compatibility` 渲染预设下起作用（此时 `Dolby Vision` + 无 HDR10 兼容层 + `true` 才默认 `hwdec=no`），原生模式下以 `hwdec` 为准，见 §5.2 |
| `video` / `video.fields_present` | 首条视频流快照与实际到达播放器的字段清单；含 `DvProfile` / `DvVersion` / `ColorTransfer` / `PixelFormat` / `Level` / `CodecTag` 以及 `ExtendedVideoType` / `ExtendedVideoSubType` / `ExtendedVideoSubTypeDescription`。缺某字段表示服务器未返回，主壳模型现会原样透传 |
| `time_pos` / `duration` | 失败时位置 |

- **脱敏（硬性）**：C++ `redactUrl()` 与主壳 `AppLogs.redactSecrets()` 双重处理。`api_key` / `access_token` / `token` / `X-Emby-Token` 等 query 或 header 值一律替换为 `***`，`PlaySessionId` / `DeviceId` 只保留前 4 位；path 段保持原样以便如实反映实际请求的 URL。`message` 不得拼接任何令牌；`PlaybackResult.stderr` 也是脱敏后内容。
- **落盘**：主壳在 `<app support>/logs/player/diagnostic_<yy-MM-dd_HH-mm-ss>.log` **无条件**逐行写入（脱敏 stderr、`playback-error` 原始 JSON、会话开始/结束行），进程未退出时即可读；单文件上限 512 KB / 2000 行，保留最近 5 份。`mpvLogEnabled` 默认值保持 `false`，其 `all=debug` 日志仍含媒体 URL 与令牌，需手动开启且分享前脱敏。
- **UI**：播放器在 `lastError` 非空且仍处于加载/缓冲态时把 `BusyOverlay` 的转圈替换为原因文字；`MPV_EVENT_END_FILE` 复位 `loading`，避免无限转圈。主壳在播放失败提示里优先展示 `playback-error.message` 并指向诊断日志。
- **不上报**：`playback-error` 在 `PlaybackReporter` 的穷尽 switch 中为 no-op，**不映射**到任何 Emby `Sessions/Playing*` 调用，也不会被当作 `end-file` 的失败 Stopped。

### 3.4 事件对拍工具与基线

主壳 `PlayerEvent.tryParse` 对字段漂移极其宽容：键名/类型写错不会抛异常，只会被 `_asXxx` 静默转成 `null`，表现为「进度停更 / 失败不再上报 / 连播失效」而 `flutter test` 仍全绿。因此任何改动本协议的行为都必须先固化基线再做对拍。

| 工具 | 作用 |
|---|---|
| `app/tool/event_parity.dart` | 常驻工具，真启动播放器采集本协议的 stdout 行并归一化。`--record` 写基线（**只能在确认当前实现就是标准答案、且改造之前**）、`--compare` 只读比对、`--watch` 打印事件流 |
| `app/tool/parity/live_baseline.jsonl` | 两集连播场景下的归一化事件骨架（严格有序的生命周期事件 + 环境事件形状 + `time-pos` 形状） |
| `tool/record_lua_baseline.py` | **一次性历史录制器**：改造前用 `ctypes` 驱动 `dist/player/libmpv-2.dll` 加载当时随包附带的 Lua 脚本，采集 7 类原始事件的字段级 golden；输出 `app/tool/parity/unit_baseline.json`，由 CMake 复制到契约测试 exe 目录。脚本退役后不能再直接重录，如需重放可从 git 历史取出旧脚本并用 `--script` 指定 |
| `app/tool/parity/README.md` | 重录规则、归一化口径与人工冒烟清单（环境禁止 UI Automation，播放交互必须人工点） |

比对**不做朴素逐行 diff**：`time-pos` 在节流后行数会骤降。工具把事件分成严格有序的生命周期事件、只比「出现过哪些、长什么样」的环境事件、以及单独校验形状与行率的 `time-pos`。JSON 只有一种数字类型，比对时把 `int` / `num` 统一成 `number`：基线里某个 `time_pos` 恰好是整数而 C++ 读到小数属正常时序差异；字符串 / 布尔 / 对象 / 数组 / 键集合仍严格比对，`reason` 被误写成整数依然会被抓到。行率断言 `count <= (T/100ms).ceil()+2` 由 `--compare --enforce-rate` 开启，**当前实现已上线 100ms 节流，日常验证应带此开关**；改造前的高频输出不能用它。

> 注意与 §4 的区别：本节的 100ms 是**播放器 → 主壳**的 stdout `time-pos` 行率；§4 的 ~10s 是**主壳 → Emby** 的 Progress 上报节流，两者是不同层的独立节流。

---

## 4. 主壳 → Emby 上报映射

主壳收到事件后映射到 Emby `Sessions/Playing*` 接口 (详见 emby_client 实现):

| 播放器事件 | Emby 调用 | EventName |
|---|---|---|
| `file-loaded` | `POST /Sessions/Playing` | — |
| `time-pos` (节流 ~10s) | `POST /Sessions/Playing/Progress` | `TimeUpdate` |
| `pause` (paused=true) | `POST /Sessions/Playing/Progress` | `Pause` |
| `pause` (paused=false) | `POST /Sessions/Playing/Progress` | `Unpause` |
| `seek` | `POST /Sessions/Playing/Progress` | `TimeUpdate` (Emby 无独立 Seek 事件) |
| `audio-track` | `POST /Sessions/Playing/Progress` | `AudioTrackChange` |
| `subtitle-track` | `POST /Sessions/Playing/Progress` | `SubtitleTrackChange` |
| `secondary-subtitle-track` | `POST /Sessions/Playing/Progress` | `SubtitleTrackChange`（Emby 仅有一个字幕索引，保留主字幕索引） |
| 周期保活 | `POST /Sessions/Playing/Ping` | — |
| `end-file` | `POST /Sessions/Playing/Stopped` | — |
| `playback-error` | 不映射（仅落盘 / UI 提示，见 §3.3） | — |

`PlaySessionId` 从 PlaybackInfo 响应一路带到所有上报调用。

---

## 5. 播放器自行发起的 Emby 请求

除流媒体 URL 外，播放器只发这两类请求 (均带 `X-Emby-Authorization` + `X-Emby-Token`，与主壳相同):

| 请求 | 时机 |
|---|---|
| `GET /Shows/{SeriesId}/Episodes?UserId=&Fields=Chapters,…&EnableImageTypes=Primary,Backdrop,Thumb,Logo&ImageTypeLimit=1` | 启动后刷新整部剧的列表 |
| `POST /Items/{Id}/PlaybackInfo` `{UserId, DeviceProfile, MaxStreamingBitrate, IsPlayback:true, AutoOpenLiveStream:true, EnableDirectPlay:true, EnableDirectStream:true, EnableTranscoding:false, StartTimeTicks?}` | 换集 / 换版本 / 换线路 |

`EnableTranscoding` 恒为 `false`（唯一例外见 §5.1 直播）。进度上报 (`Sessions/Playing*`) 仍完全由主壳负责。

### 5.1 永不转码（设计约定）

本播放器只播放媒体原始文件，**任何情况下都不请求服务端转码**。这是产品级取舍，不是可关闭的设置项。

- **请求侧**：主壳 `prepare()` 与 `_resolvePlayback()`、播放器 `EmbyApi::postPlaybackInfo()` 全部发送 `EnableTranscoding=false`；`DeviceProfile.TranscodingProfiles` 为空数组（保留空键以兼容部分服务端），`DirectPlayProfiles` 不声明容器/编码限制（省略字段即通配），`pgssub` / `dvdsub` 声明为 `External` 由 mpv 自行渲染，不要求服务端烧录。
- **URL 侧**：主壳 `EmbyClient::buildStreamUrl()` 与播放器 `EmbyStream::buildPlaybackUrl()` 都**不再采用** `MediaSources[].TranscodingUrl`。当服务器判定 `SupportsDirectPlay` / `SupportsDirectStream` 均为 false 时，客户端强制自拼 `/Videos/{Id}/stream.{Container}?Static=true&MediaSourceId=...&api_key=...&DeviceId=...`（并带 `PlaySessionId` / `StartTimeTicks`），把原始字节交给 libmpv 解码；`playMethod` 报 `DirectPlay`。
- **mp4 音频双连接**：`Container` 属于 mp4 / m4v / mov 且音轨全部内嵌时（`splitAudioConnectionTrackCount()`），播放器 `loadfile` 时用 `audio-files=[同一 URL]` 再开一条连接专读音频，主连接只读视频；Emby 第 N 条音轨映射到 mpv `aid = 内嵌音轨数 + N`，`sub-add` 的 sid 基数相应翻倍（同一文件被打开两次，内嵌字幕也被列两次）。某些 mp4 把视频与音轨交错存放在相距十几到几十 MiB 的位置，单连接按时间序读包时每次跨区间都穿透成一次新的 HTTP Range 请求，导致 `paused-for-cache` 长时间不结束；双连接后各自顺序读，与交错跨度无关。mkv 等其它容器不受影响。
- **流缓冲**：播放器固定下发 `stream-buffer-size=16MiB`（列入 `protectedOptions()` / `_reservedMpvOptions`），作为不满足双连接条件时的兜底；不再无限加大，过大的缓冲会让拖动前先顺序读穿整段数据。取证与判读见 `docs/troubleshooting.md §3`。
- **空源兜底**：`PlaybackInfo` 返回空 `MediaSources` 时，回退到 `prepare()` 已取得的源列表 / 启动负载里的全部 `MediaSources`，以便仍能拿到 `MediaSourceId`；两者皆空才报明确错误。
- **失败提示**：播放器内经 `FluInfoBar` 给出「服务器未提供可直连的原始文件；本播放器已禁用转码」的明确原因，主壳复用既有错误文案展示结果。
- **唯一例外**：`TvChannel` 直播流由服务端打开，仍发送 `EnableTranscoding=true` 与 `AutoOpenLiveStream=true`，并保留 `LiveTv` 专用 URL 分支；`.strm` 直链不经过服务端转码，行为不变。
- **已知代价**：`Static=true` 要求账号具备原始文件直连/下载权限，远程或反向代理环境可能受限；受编码或权限限制的媒体将无法播放。此代价已确认接受，不做转码回退。

## 5.2 解码策略与 HW/SW 切换

- **数据来源**：主壳 `MediaStream` 完整透传 Emby 视频流的 `VideoRange` / `VideoType` / `Profile` / `DvProfile` / `DvVersion` / `Level` / `BitDepth` / `PixelFormat` / `Color*` / `CodecTag` / `ExtendedVideoType` / `ExtendedVideoSubType` / `ExtendedVideoSubTypeDescription`。`StartupPayload` 通过 `MediaSourceInfo.toJson()` 重序列化，未建模的字段会永久丢失，改字段时两端必须同步。
- **原生视频输出（2026-11-09 起）**：旧 OpenGL 渲染 API 内部是 `vo_gpu` 渲染器，不做杜比视界 RPU 重塑，纯 DV（P5）偏绿偏紫且与软/硬解无关；mpv 0.42 新增的 D3D11 渲染 API 内部仍是同一渲染器。因此非兼容预设改为参考播放器的结构：顶层窗口 → `WindowContainer`（视频窗口，作为 mpv `wid`）→ `WindowContainer`（透明叠层窗口，承载全部 QML 界面）。叠层必须用 Qt 的 Direct3D 11 后端，OpenGL 子窗口无法透明叠在 mpv 的 flip-model 交换链上。叠层里标题栏由 `TopBar.manualDrag` 调 `startSystemMove()` 拖动（QWindowKit 无法对子窗口做命中测试）。顶层窗口被激活（Alt+Tab、任务栏）时 `Main.qml` 把激活转交叠层，否则键盘焦点停在没有快捷键的顶层窗口上；mpv 每次建立视频输出都会在视频窗口里新建子窗口，`fileLoaded` 后把叠层重新置顶。libmpv 为 shinchiro 20261108（mpv 0.42.0、libplacebo 7.387，含 P7 FEL）。
- **子窗口客户区**：QWindowKit 的全局原生事件过滤器在顶层窗口处理消息期间，会按顶层窗口的边框规则回答**任何** HWND 的 `WM_NCCALCSIZE`。最大化、还原、缩放、进出全屏时被同步缩放的视频窗口与叠层窗口因此也吃到 Windows 11 的顶边修正：客户区整体下移一个可见边框宽度（150 % 缩放下 2 px），底部被裁掉同样宽度，叠层还会累积（QWindowKit 1.5.1 与上游 main 相同）。`Main.qml` 对两个窗口调用 `MpvPlayer::guardChildWindow()`（`child_window_guard.cpp`）：用 `SetWindowSubclass` 子类化其 HWND，把 `WM_NCCALCSIZE` 直接交给 `DefWindowProc`，与 Qt 对无自定义边距窗口的默认处理一致；Qt 重建 HWND 时自动重装。今后在顶层窗口里新增的原生子窗口也要调用它。
- **原生模式已知限制（暂时接受）**：QWindowKit 的命中测试穿不过子窗口，顶边缩放只剩顶层窗口最上方 1 px 边框（`HTTOP`），Windows 11 悬停最大化按钮弹出的贴靠布局（Snap Layouts）不出现；左、右、下边框缩放正常。标题栏按下后移动 ≥ 4 px 才开始拖动（每次按下只触发一次），双击切换最大化；全屏时两者都不响应，与 QWindowKit 标题栏一致。「兼容」预设不受影响。
- **默认策略（可用性优先）**：`render_contract.cpp::detectDisplayKind()` 识别服务器真实写法 `VideoRange="DolbyVision"` 及 `ExtendedVideo*`；`isPureDolbyVision()` 只在明确证据（Profile 5 / `dvhe.05` / 描述含 "no HDR"）下判为「无 HDR10 兼容层的纯 DV」。**只有纯 DV 且 `doviSoftwareDecode=true` 才 `hwdec=no`**：`DoviProfile81` / "Profile 8.1 (HDR10 compatible)" 这类带基线的 DV、HDR10、SDR 一律沿用 `hardwareDecode`。元数据缺失或含糊时默认硬解，避免把能正常播放的 4K HEVC 推入软解导致缓冲超时。
- **播放器内开关**：`PlaybackSession.decodeMode` (`"HW"` / `"SW"`) 暴露到控制栏，以**文字**（不只靠颜色）显示当前生效解码器；点击 `toggleDecodeMode()` 经 mpv 可写属性 `hwdec` 即时切换（实测 `hwdec-current` 在 `d3d11va-copy` 与 `no` 之间立即变化，无需 reload；`video-reload` 命令在该版本不可用也无必要）。选择仅作用于本次播放器进程，跨集/版本保留，不回写主壳偏好；`playback-error.hwdec` 记录实际生效值。换集时由 `applyDecodeMode()` 统一重设，也修复了旧版 `hwdec=no` 不复位的问题。
- **网络容错**：`network-timeout=30` 与 `stream-lavf-o=reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_delay_max=31`。`reconnect*` 属 FFmpeg **流/协议层**，参考实现的 `demuxer-lavf-o` 会让 mpv 报 `Could not set AVOption reconnect='1'` 并静默忽略；两者均列入 `protectedOptions()` / `_reservedMpvOptions`。

## 6. 主壳侧功能 (不影响本协议)

- **Trakt 同步** (参考: 支持Trakt同步 / addTraktHistory): 登录、凭据与推送全部在主壳内完成
  (`lib/trakt/`), 播放器不参与, 因此 `playbackOptions` 不新增字段。参考实现把
  `addTraktHistory` / `enableTraktSync` / `traktWatchedThreshold` 放在播放器侧; 我们改在主壳侧,
  因为只有主壳拿得到条目的 Emby provider id 与 Trakt 凭据。播放结束时主壳通过
  `PlaybackService.onPlaybackFinished` 拿到条目 id 与观看比例, 超过阈值才推送。

## 7. 未来扩展 (预留, 首期不实现)

- 反向控制通道 (Shell → Player): 目前靠子进程独立 UI 控制。**stdin 已被启动握手占用**
  (长度前缀帧 + 父写完即关闭写端),后续如需主壳控制播放,必须改用本地 socket / 命名管道,
  **不得复用 stdin**。
- 其他播放器能力应通过新的结构化字段扩展，不得复用或覆盖认证与事件协议选项。
