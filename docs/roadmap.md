# sealPlayer 功能路线图

与参考实现（`sampleplayer/`，HillsLite.exe + HillsPlayer.exe）逐项对比的功能对照清单（32 项均已实现 ✅）。
依据：从 `HillsPlayer.exe` qrc 中解出的 32 个 QML 源文件、两个二进制的字符串表，以及
`app/` / `player/` 现有代码。Anime4K 明确不做，不在本表内。

图例：**P0** 核心播放流程 · **P1** 常用体验 · **P2** 增值功能 · **P3** 边缘功能 · ✅ 已完成

---

## 一、播放器（`player/`）

### P0 — 核心播放流程

| # | 功能 | 参考实现 | 已实现要点 |
|---|---|---|---|
| 1 ✅ | **剧集列表 / 上一集下一集 / 自动连播** | 主壳把 `episodes` / `playlistItems` 放进 startup payload；播放器有 `PlaylistSheet`（缩略图、已看标记、进度条）、`SkipPrevious/SkipNext`、`Shift+,` / `Shift+.`；`switchEpisode()` 时播放器自行调用 `/emby/Shows/{id}/Episodes`、`/Items/{id}/PlaybackInfo`、`/Sessions/Playing`（`HttpClient` / `Repository` 类） | 剧集列表（`PlaylistPanel`：缩略图、已看标记、进度条）+ 上一集/下一集（按钮 + `Shift+,` / `Shift+.`）+ 播放结束自动连播；startup payload 下发剧集列表 |
| 2 ✅ | **播放器内切换版本（MediaSource）** | `SourceButton` + `switchSource()` | 播放器内「版本」按钮 + `SourceButton`/`switchSource`，支持在多个 MediaSource 间切换 |
| 3 ✅ | **章节** | 进度条章节标记 + 悬停显示章节名/时间 + 点击跳转；`PgUp` / `PgDn` 上下章 | 进度条章节标记 + 悬停显示章节名/时间 + 点击跳转；`PgUp` / `PgDn` 上下章 |
| 4 ✅ | **缓冲信息** | 进度条第二层显示已缓冲位置（`demuxer-cache-time`）；右上角缓冲速度（`cache-speed`） | 进度条第二层显示已缓冲位置（`demuxer-cache-time`），右上角显示缓冲速度（`cache-speed`） |
| 5 ✅ | **右键菜单** | 重新加载、截图（`screenshot-to-file` → `Pictures/<App>/Screenshots`）、缩放模式（适应/拉伸/裁剪：`panscan` / `keepaspect` / `video-zoom`）、统计信息（`I`，mpv stats）、快捷键指南 | 右键菜单：重新加载、截图（保存到 Pictures）、缩放模式（适应/拉伸/裁剪）、统计信息（`I`，mpv stats）、快捷键指南 |

> #1 需要同时改 payload 协议（新增 `episodes`）并在播放器内加 Emby HTTP 客户端，是 #2、#5、#9 的基础。

### P1 — 字幕

| # | 功能 | 参考实现 | 已实现要点 |
|---|---|---|---|
| 6 ✅ | **字幕设置面板** | 字体（枚举系统字体）、延迟、大小、位置、描边、阴影偏移、缩放、粗体、ASS 覆盖（No/Yes/Scale/Force/Strip）、恢复默认；次字幕独立的延迟/位置/ASS 覆盖（`secondary-sub-delay/pos/ass-override`）；主壳下发 `sub-color` / `sub-border-color` / `sub-shadow-color` | 完整字幕设置面板：字体/延迟/大小/位置/描边/阴影偏移/缩放/粗体/ASS 覆盖/恢复默认，次字幕独立延迟与位置；主壳下发 `sub-color` / `sub-border-color` / `sub-shadow-color` |
| 7 ✅ | **添加本地字幕文件** | FileDialog → `sub-add`，可挂主/次字幕 | FileDialog → `sub-add`，可挂主/次字幕（UI 入口已补齐） |
| 8 ✅ | **在线字幕搜索**（P2） | OpenSubtitles + ASSRT：语言/提供方选择、压缩包内选文件、下载进度 | 播放设置面板「在线搜索字幕… / 在线搜索次字幕…」→ `OnlineSubtitlePanel`：关键词（默认"剧名 SxxEyy"/片名，500ms 防抖）、OpenSubtitles/ASSRT 切换、语言筛选（简/繁/英/日/韩，仅 OpenSubtitles）、结果列表（格式/语言/下载次数/海报）；OpenSubtitles `GET /api/v1/subtitles` + `POST /api/v1/download`（`Api-Key` 头），ASSRT `sub/search`（每页 15，加载更多）+ `sub/detail`（`filelist` 多文件时勾选下载，显示"正在下载 n/m"）；下载到 `%TEMP%/sealPlayer/subtitles` 后 `sub-add` 挂为主/次字幕。凭据由用户在主壳「设置 → 播放器 → 在线字幕」填写，经 `playbackOptions.onlineSubtitles` 下发；rar/zip 压缩包本身不解压（ASSRT 提供 filelist 时逐文件下载） |

### P1 — 片头片尾

| # | 功能 | 参考实现 | 已实现要点 |
|---|---|---|---|
| 9 ✅ | **跳过片头片尾** | 跳过片尾（从结尾倒推时长）；两种模式：显示跳过按钮 / 5s 倒计时自动跳过（可点击取消）；按剧集手动设置片头起止、片尾时长（"用当前位置"按钮），持久化到 `skip_intro_outro_config.ini` | `SkipSettingsPanel`：按剧集手动设置片头起止、片尾时长（「用当前位置」）、显示跳过按钮 / 5s 倒计时自动跳过（可取消）、「清除本剧设置」，持久化到 `skip_intro_outro_config.ini`；无手动配置时按 Emby `IntroStart` / `IntroEnd` / `CreditsStart` 章节标记 |

### P1 — 交互 / 窗口

| # | 功能 | 参考实现 | 已实现要点 |
|---|---|---|---|
| 10 ✅ | **音量** | 滚轮 ±4，上限 200%（`volume-max`）；`M` 静音；调节时浮层提示 | 滚轮 ±4、上限 200%（`volume-max`）、`M` 静音、调节时浮层提示 |
| 11 ✅ | **窗口** | 置顶按钮；记忆窗口位置/最大化状态（主壳传 `geometry` / `maximize` / `fullscreen`）；光标自动隐藏；关闭时先 cleanup 再退出 | 置顶按钮；记忆窗口位置/最大化/全屏状态（`geometry` / `maximize` / `fullscreen`）；光标自动隐藏；关闭时先 cleanup 再退出 |
| 12 ✅ | **错误对话框 + InfoBar 提示条** | 成功/信息/警告/错误提示（截图已保存、字幕下载失败等） | `FluInfoBar` 成功/信息/警告/错误提示（截图已保存、字幕下载失败等）+ 错误对话框 |
| 13 ✅ | **控制栏信息与布局** | 底部显示标题/副标题（`S01E02 - 集名`）；窗口 < 800px 折叠为 More 菜单；主题色跟随主壳（`desktopThemeColoIndex`） | 控制栏底部显示标题/副标题（`S01E02 - 集名`）；窗口 < 800px 折叠为 More 菜单；主题色跟随主壳 |
| 14 ✅ | 倍速 | 长按 `→` 倍速；速度按钮弹出 8 档预设菜单（反编译 SpeedButton 无滑杆） | 长按 `→` 倍速 + 速度按钮 6 档预设菜单（与参考等价） |

### P2 / P3 — 其它

| # | 功能 | 参考实现 | 已实现要点 |
|---|---|---|---|
| 15 ✅ | **弹幕**（P2） | dandanplay 搜索/匹配、本地 XML、原生 QML 渲染；透明度/缩放/速度/行数/同步偏移/粗体/合并重复/简繁转换；导出 `Hills_Danmaku_*.xml`；`D` 键开关 | 播放器内置 `DanmakuManager`（C++）+ `DanmakuOverlay`/`DanmakuItem`（原生 QML 渲染）：dandanplay v2 搜索/剧集列表/文件匹配/取弹幕（`X-AppId`+`X-Timestamp`+`X-Signature` 签名鉴权，接口地址与 AppId/AppSecret 在弹幕面板内填写，存 `%LOCALAPPDATA%\sealPlayer-player\danmu_config.ini`；未填凭据时只能读本地弹幕，界面给出提示）；本地 dandanplay XML 解析与导出（`Hills_Danmaku_<标题>_<yyyyMMdd-HHmmss>.xml`）；滚动/顶部/底部三种弹幕分轨调度（轨道占用与行数上限、屏幕弹幕上限、无空轨丢弃、后退 seek 复位、暂停时冻结）；透明度/缩放/滚动速度/同步偏移/滚动·顶部·底部行数/粗体/合并重复（0.5s 内同文合并并显示 ×N）/简繁转换（dandanplay `chConvert`）；`D` 键开关、控制栏弹幕按钮 → 弹幕面板（设置 + 搜索/匹配/打开本地/导出/清空） |
| 16 ✅ | **播放器日志**（P1） | `log-file` / `msg-level`，主壳开关 + 路径 | 主壳日志页开关 `mpvLogEnabled` + 隐私提示；播放器 `msg-level=all=warn/debug`，开启时写 `<logs>/player/yy-MM-dd_HH-mm-ss.log` |
| 17 ✅ | 渲染（P2） | `gpu-next`、`target-colorspace-hint`（HDR 直通）、杜比视界自动切 `gpu-next + sw`、HDR/SDR 优先 | 新增渲染策略层 `player/src/render_contract.*`：按 Emby 视频流的 `VideoRange`/`VideoType`/`Profile`/`DvProfile` 判定 SDR / HDR / 杜比视界；主壳「设置 → 播放器 → 播放与渲染」新增 **显示优先级**（自动 / 杜比视界优先 / HDR 优先 / SDR 优先 → mpv `target-prim` + `target-trc`：auto / bt.2020+pq / bt.709+gamma2.2）、**HDR 直通**（`target-colorspace-hint` = auto/yes/no）、**杜比视界软解修正颜色**（杜比视界内容强制 `hwdec=no`，让 ffmpeg 应用被硬解丢掉的 RPU 元数据，即参考实现的 "gpu-next + sw"）；切换剧集/版本时按新视频流重新应用策略；播放器「播放设置」显示当前视频动态范围。说明：mpv 0.41 起 `vo=gpu-next`（libplacebo）是唯一的 GPU 渲染器（旧的 `vo=gpu` 已移除），我们内嵌的 render API 走的正是它；但该 API 只提供 OpenGL 后端，而 HDR 直通需要 D3D11/winvk/Wayland 上下文，故直通元数据在当前架构下不会真正交给显示器（界面已注明） |

---

## 二、主壳（`app/`）

| # | 优先级 | 功能 | 参考实现 | 已实现要点 |
|---|---|---|---|---|
| 18 ✅ | P1 | **服务器线路** | 一个服务器多条 URL；启动时按顺序自动选首条可用；播放器内可切换 | 编辑服务器对话框维护线路；启动按主地址→线路顺序探测 `/System/Info/Public` 选首个可用；侧栏服务器菜单可切换；播放器右键"服务器线路"子菜单切换并回传 `route-changed`，主壳跟随 |
| 19 ✅ | P2 | **私密服务器** | 隐藏/显示 | 编辑服务器"私密服务器"开关；侧栏眼睛按钮显示/隐藏私密服务器（隐藏时不在列表、聚合页、搜索中出现，活动服务器被隐藏则切到首个可见） |
| 20 ✅ | P2 | **备份与还原** | 本地 / WebDAV，含所有服务器账号密码，可选本机设置 | 设置新增「备份与还原」页：备份 JSON（`sealPlayerBackup-<时间>.json`，含所有服务器 profile + 访问令牌，本应用不保存密码故备份令牌；「同时备份本机设置」开关决定是否附带 AppPreferences）；本地备份/还原走文件对话框；WebDAV 配置对话框（地址/用户名/密码/文件路径，默认 `/sealPlayer/sealPlayerBackup.json`，校验地址格式）→ `MKCOL` 建目录 + `PUT` 覆盖上传 / `GET` 下载；还原前提示「还原将覆盖当前已存在的服务器」，还原后重连（令牌失效则标记需重新登录）；页脚提示「备份数据包含所有服务器帐号及凭据信息」 |
| 21 ✅ | P3 | **Trakt 同步** | 已看状态同步、登录/登出 | 设置新增「Trakt」页：开关（**支持Trakt同步**）、客户端 ID（在 trakt.tv/oauth/applications 创建的应用；Trakt 已弃用桌面端的 client secret，故只填 ID）、**已观看阈值**（%，参考 `traktWatchedThreshold`）；登录走 OAuth 设备码流程：`POST auth.trakt.tv/oauth/device/code` 取短码 → 用户在浏览器 `trakt.tv/activate` 输入 → 轮询 `POST auth.trakt.tv/oauth/device/token`（按 HTTP 状态区分待授权 400 / 已授权 200 / 已被拒 418 / 已过期 410 / 太快 429），令牌写进系统安全存储（`sealplayer.trakt.tokens`），**登出 Trakt** 时 `oauth/revoke` 并清除（确认弹窗「确定要注销 Trakt 吗」）；播放结束（含播放器自行切集时按旧条目的结束位置判断）若观看比例 ≥ 阈值则 `POST api.trakt.tv/sync/history` 推送 movies/shows/episodes，用 Emby 的 Imdb/Tmdb/Tvdb provider id （Trakt 按 trakt→imdb→tmdb→tvdb 依次匹配，单集只需自身 id）；Trakt 解析不到的 id 会在响应 `not_found` 中回报，视为推送失败。与参考实现不同：参考把 `addTraktHistory` 放在播放器侧，我们放在主壳侧（主壳才拿得到条目的 provider id 与 Trakt 凭据），故 IPC 负载不变 |
| 22 ✅ | P2 | **外部播放器** | PotPlayer / 外部 mpv 路径、外部 mpv 套用系统代理、详情页显示按钮 | 仅做外部 mpv（PotPlayer 按用户决定不适配）：设置「外部播放器」开关/路径（空则走 PATH）/系统代理开关；详情页「使用外部 mpv 播放」按钮；`--script=` 注入同一份 reporter.lua，`HILLS_MPV_EVENT` 复用 PlaybackReporter 上报；`--start/--aid/--sid/--sub-file/--force-media-title/--http-proxy`（应用代理优先，否则读注册表 Internet Settings） |
| 23 ✅ | P3 | 自定义 `mpv.conf` | 在编辑器中打开、整份注入 | 设置「播放器」页新增 **自定义 mpv.conf** 编辑器（存到 `<app support>/config/mpv.conf`）＋「在编辑器中打开」按钮（用系统默认程序打开同一文件，外部改完回来重新进页面即可看到）；主壳把该文件路径随负载下发（`playbackOptions.mpvConfig`），播放器在 `mpv_initialize()` 之前用 mpv 的 `include` **整份注入**（mpv 只在初始化时读配置文件，所以必须在播放器对象创建前交给它）；于是任意 mpv 选项都能手写。主壳的结构化选项（硬解 / 渲染 / 字幕 / 缓存 / 代理 / 证书）经 libmpv API 以命令行优先级设置，仍然压过配置文件，`vo=libmpv` 渲染协议也不可被覆盖；文件不存在或为空时不注入。白名单式 `extraMpvOptions` 保留，二者并存。原生测试 `player/tests/mpv_config_include_test.cpp`（独立目标 `sealPlayer-player-mpv-tests`，直接驱动 libmpv 核心）验证：文件里的选项在 `mpv_initialize()` 前生效、未知选项不阻断初始化、文件缺失时静默忽略 |
| 24 ✅ | P1 | **自定义字幕字体与默认样式** | 导入 TTF → `sub-fonts-dir`；颜色/描边色/阴影/粗体/ASS 覆盖 | 设置页"已导入字体"导入/删除 → `<support>/fonts`，随 `subFontsDir` 下发；默认样式全部可设（参考播放器仅用 `sub-font`，无 fonts-dir，此处按 mpv 文档实现） |
| 25 ✅ | P1 | **更新检查** | "发现新版本 / 请更新后继续使用" | GitHub Releases `releases/latest` 语义化版本比较；启动时检查（可关）+ 关于页手动检查/查看发布页；无后端故不做强制更新 |
| 26 ✅ | P2 | **修改密码** | — | 侧栏服务器菜单"修改密码" → `POST /Users/{Id}/Password` |
| 27 ✅ | P1 | **演职人员页** | 点击 cast → 该人作品列表 | 详情页 cast 可点，进入 `ItemListScreen(Person)`（PersonIds 递归查询） |
| 28 ✅ | P2 | **收藏页分类** | 电影/剧集/单集/合集/演职人员/频道/视频 | 收藏页分类筛选条（全部 + 7 类）；演职人员走 `/Persons?IsFavorite`，频道走 `/LiveTv/Channels?IsFavorite` |
| 29 ✅ | P2 | **首页每日推荐** | 可按分级/类型过滤 | 首页顶部横幅改为每日推荐：`SortBy=Random` 抽取未观看电影/剧集，按日期键缓存（当天不重抽）；设置「每日推荐」开关 + 「每日推荐过滤」多行文本（分级或类型，逐行），命中的影片不进入推荐 |
| 30 ✅ | P2 | 详情页小功能 | 跳转到指定集数、显示上次观看日期、标记观看进度、从"继续观看"移除、"更多来自 X" | 季页「跳转到指定集数」按钮（滚动并高亮该行）；详情页元信息行显示上次观看日期（设置「显示上次观看日期」可关）；「更多」菜单：标记观看进度（百分比滑杆 → `Sessions/Playing/Stopped`）、从继续观看移除（`Items/{id}/HideFromResume?Hide=true`）；「更多来自 X」横栏（单集 → 同季其余集；其它 → 首个制作公司 `StudioIds` 的电影/剧集） |
| 31 ✅ | P1 | **主题模式** | 深/浅/跟随系统 | `themeMode` 偏好（深色/浅色/跟随系统）；`SealPalette` ThemeExtension + `context.seal`，浅色调色板；主题色两种模式均生效 |
| 32 ✅ | P3 | 边缘功能 | 电视直播 / strm 直链、磁盘视频缓存、HTTP/2 开关 | **电视直播**：频道条目（Emby `Type` = `TvChannel`）不再进详情页，而是新的直播页（台标 + 播放按钮）；主壳用 `POST /Items/{Id}/PlaybackInfo`（`AutoOpenLiveStream=true`）让服务器打开直播流，**电视直播直链播放**开关决定播频道的 `DirectStreamUrl`（直链）还是服务器端（`/LiveTv/LiveStreamFiles/{LiveStreamId}/stream.{container}`，无 `LiveStreamId` 时用 `/LiveTv/Channels/{Id}/stream`）；直播没有剧集列表，播放器不加载 playlist。**strm 直链**：`.strm` 条目（媒体源 `Container` = `strm` 或路径以 `.strm` 结尾）在**strm 直链播放**开启时播服务器给出的 `DirectStreamUrl`，关闭时由服务器代理（`/Videos/{Id}/stream`，`.strm` 不带容器后缀）。**普通影音（2026-11-08 修正）**：`DirectStreamUrl` 并非只服务 strm/直播——反编译 `FUN_140186a90.c:104-111` 显示参考播放器在普通库文件上也用它，但会补 `/emby` 反代前缀；为空时才自拼 `Static=true` 官方端点。详见 `docs/protocol.md §5.1`。**磁盘视频缓存**：设置里可把解复用缓存写入磁盘（mpv `cache-on-disk=yes` + `demuxer-cache-dir` + `demuxer-cache-unlink-files=whendone`，Windows 上缓存文件播放期间被占用不能提前删除），上限即 `demuxer-max-bytes`，并提供“清空磁盘缓存”。**HTTP/2**：播放器自己的 Emby 请求允许协商 HTTP/2（Qt `Http2AllowedAttribute`），主壳侧开关在「设置 → 网络」。限制：媒体流由 mpv 拉取，FFmpeg 的 HTTP 协议没有 HTTP/2 选项、本构建也未链接 libcurl，所以流本身仍是 HTTP/1.1（参考实现靠 `rhttp` 走 HTTP/2）；Dart 侧 HTTP 客户端同理仍为 HTTP/1.1 |

---

## 三、已对齐

多服务器 · 跨服务器聚合搜索 · 搜索历史 · 首选版本/音轨/字幕语言 · 次字幕 · 硬解预设 ·
缓存大小/时长 · 强制立体声 · 拉伸图形字幕 · 代理 / 忽略证书 · 关闭到托盘 ·
播放时隐藏主壳 · 默认全屏 · 快进快退步长 · 海报评分 / 封面缩放 / 隐藏首页模块 ·
数据 / 图片缓存 · 进度上报 / Ping

---

## 四、明确不做

- Anime4K 超分（参考实现为 Pro 功能，GLSL shader 集）
- 移动端专属：Exo 播放器、Material You、手势控制、传感器方向、画中画、电量显示
- 内购 / Pro 解锁

---

## 参考资料

- 参考 QML 源文件（本地，已 gitignore）：`.claude/re/qml/*.qml`
- 参考播放器 Emby URL 模板、mpv 选项、持久化文件名：`.claude/re/hillsplayer_strings.txt`
- 参考主壳中文 UI 字符串（设置项全集）：`.claude/re/appso_zh.txt`
- IPC 协议：[`protocol.md`](protocol.md)
