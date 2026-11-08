# 播放失败排查手册

适用：点播后播放器窗口一直停在「正在加载…／正在缓冲…」、黑屏退出，或主壳提示「没能载入内容」。

## 1. 先拿到证据

1. 打开主程序 →「设置 → 播放器 → 日志」→ 点「打开文件夹」。
   - `diagnostic_<时间戳>.log`：**默认生成**，每次播放一份，已隐去访问令牌，可直接分享。
   - `yy-MM-dd_HH-mm-ss.log`：仅当「播放器日志」开关打开才有，是 `all=debug` 全量 mpv 日志，**含媒体地址与令牌，分享前必须脱敏**。
2. 复现一次失败播放，取最新的 `diagnostic_*.log`。
3. 若播放器最终退出，把主壳错误提示里的「技术详情」全文一并复制。
4. 在 Emby 网页端点开该片「媒体信息」，记录：Container、视频编码 / Profile / Level / VideoRange / VideoType / DvProfile、音频编码、字幕格式、Path、是否 ISO / BDMV 原盘 / 多部分 / `.strm`，以及 SupportsDirectPlay / SupportsDirectStream。

> 诊断日志里 `[stderr]` 是 mpv 警告，`[playback-error]` 是结构化事件，`[session]` 标记会话起止。

## 2. 产品前提：永不转码

本播放器只播放媒体原始文件，**不请求服务端转码**（见 `docs/protocol.md §5.1`）。服务器不给直连时，客户端强制 `Static=true` 拉原始文件交给 libmpv。因此「某一部片播不了、另一部能播」通常是**该片的封装 / 编码 / 权限差异**，而不是播放器对某类格式整体不支持。已接受的代价见 `README.md`。

## 3. 用日志区分根因

| 根因 | 日志里的组合 | 下一步 |
|---|---|---|
| **D. 交错 mp4 的 HTTP seek 风暴**（已定位并修复） | `code="buffer_timeout"` + `duration` 已知但 `time_pos=0` + `paused-for-cache` 持续；mpv 全量日志里大量 `stream level seek from A to B` 在两个相距数 MiB 的位置来回跳，结尾 `AVIOContext: ... N seeks`（N 达数十次而只读取十几 MiB） | 见下方「已知根因：交错 mp4」；播放器已默认设 `stream-buffer-size=32MiB`（见 `docs/protocol.md §5.1`），正常无需用户操作 |
| **E. 播放中途卡住**（交错 mp4 后段） | `code="stall_timeout"`，`time_pos` > 0（如 61 s）；mpv 日志 `stream level seek` 在两个相距数十 MiB 的位置来回跳 | 播放器对 mp4 已默认音频双连接（见下方 2026-11-09 节）；仍出现时附 mpv 全量日志反馈 |
| **A. 纯 DV 默认软解** | `display_kind="Dolby Vision"` + `dovi_software_decode=true` + `hwdec="no"`，且 `video.fields_present` 含 `DvProfile` / `ExtendedVideoSubType`（Profile 5 等无 HDR10 兼容层）+ `code="load_timeout"` / `"buffer_timeout"` | 直接在播放器控制栏点 HW/SW 切到 HW 再播；能播即证实。带 HDR10 兼容层的 DV 默认硬解，不会走这条 |
| **B. 直连形态 / 权限** | `static=true` + mpv 警告 `HTTP error 403` / `404` / `Failed to open`；`url_path` 为 `stream.` 或 `stream.mp4` 但 `container=mkv\|ts\|iso`；`play_method=DirectStream`、`url_host` 不是 Emby 主机；Emby 媒体信息里 `RequiresOpening=true` 或为 ISO / BDMV 原盘 | 检查账号「允许媒体下载 / 原始文件访问」权限、原始文件是否在线、是否原盘或多部分；把 `url` 里的 `***` 换回真实令牌后用 `curl -I` 看状态码 |
| **C. 解码 / 容器能力** | `format not recognized` / `moov atom not found` / `Invalid data` / `Unsupported codec`；`attempt=1..5` + `code="end_file_error"`，最后 `code="load_failed_giveup"` + `mpv_error` | 换一个播放器打开同一 URL 复现；记录视频/音频编码组合（HEVC DV Profile 7、TrueHD、DTS-HD、PGS、ISO/BDMV） |

### 解码默认口径（2026-11-08 起）

服务器 `ExtendedVideoSubTypeDescription` 会标明 DV 片是否带 HDR10 兼容层：

- 有兼容层（`DoviProfile81` / "Profile 8.1 (HDR10 compatible)" 等）→ **默认硬解**，与 SDR / HDR10 一致；
- 无兼容层的纯 DV（Profile 5 / `dvhe.05`）→ `doviSoftwareDecode` 开启时**默认软解**修正颜色；
- 元数据缺失或含糊 → 默认硬解，优先保证能播。

播放器控制栏右侧的 HW/SW 文字按钮显示当前生效解码器，点击即时切换（不重载、不写回设置、跨集保留）。`diagnostic_*.log` 的 `load_started` 里 `hwdec` 是实际生效值，`video.fields_present` 可看到判定依据。旧版 `display_kind=Unknown` 是因为主壳 `MediaStream` 模型丢了 `ExtendedVideo*` 字段且判定不认 `VideoRange="DolbyVision"`，现已修复（见 `docs/protocol.md §5.2`）。

### 已知根因：交错 mp4 的 HTTP seek 风暴（2026-11-08，A/B 取证确认）

**症状**：《生化危机：爆发夜》（mp4 / HDR10+ / 4K HEVC / 17.7 GB）一直「正在缓冲」不退出；同服务器 mkv 片正常。mpv 读到了 `duration=5629.626`，但 `time_pos` 恒 0、`paused-for-cache` 持续到 15 s 看门狗超时。

**取证**：用发行包内的 `libmpv-2.dll` 直接对同一 URL 做选项矩阵（不经过主壳）。裸基线（零产品选项）60 s 未起播，产品全套 48–53 s 才输出第一帧，而 mkv 对照 3.3 s 起播。全量 mpv 日志显示该 mp4 的视频与音轨数据交错存放在相距约 12 MiB 的两处，demuxer 按时间序读包时反复跨区间 seek：`stream level seek from 11905664 to 23754577` → `from 23755788 to 11894188` …，每次只前进几 KiB。mpv 默认 AVIO 缓冲仅 128 KiB，覆盖不了这个跨度，于是每个小 seek 都穿透成一次新的 HTTP Range 请求（Cloudflare `BYPASS`、无连接复用，每次约 0.5–1 s）。结果是 60 s 内 **86 次 seek 只读完 11.2 MiB 的 `moov`，`mdat` 一帧都没读到**。mkv 顺序读，仅 2 次 seek。

另经只读 HTTP 探测排除：五种 URL 形态（裸 `DirectStreamUrl`、`/emby` 前缀、官方 `Static=true` 端点及其 `/emby` 变体）带/不带 `X-Emby-Token` 全部 `206 Partial Content` + `Accept-Ranges: bytes`，12 MiB 大块 0.8–1.1 s 读完；该 mp4 是 faststart（头部 `ftyp` + `moov`）。**服务端、Range、鉴权、带宽、容器、URL 形状均无关**。第三方播放器用与失败日志逐字相同的 URL 正常硬解播放，也印证了这一点。因此前两轮针对 URL 的改动（补 `/emby`、改走 `Static=true`）已全部回退。

**修复**：`stream-buffer-size=32MiB`（`player/src/playback_contract.cpp::buildPlaybackMpvOptions()`），列入 `protectedOptions()` / `_reservedMpvOptions`。A/B 结果：seek 从 86 次降到 8 次、读取 53 MiB、首帧 3.0–3.6 s；`8MiB` 不足以覆盖交错区间（仍卡死），`16/64MiB` 亦有效；拖进度条到 1200 s 正常，**保持可 seek**（不同于 `stream-lavf-o=seekable=0` 那种会废掉进度条的做法）。mkv 对照无回归。

### 后续：交错跨度超过缓冲 → 改为音频双连接（2026-11-09）

**症状**：6247（4K DV P8.4 mp4）起播正常，播到约 61 s 进入 `paused-for-cache`，拖动后仍卡；旧版诊断把它误报为「15 秒内未开始播放」。

**取证**（发行包 libmpv 直跑，100 s，`.claude/tmp/probe_ab.py`）：61 s 之后音视频数据相距约 34 MiB（12 MB ↔ 46 MB），超出 32 MiB 流缓冲，又回到每次跨区间一次 Range 请求。

| 方案 | 首帧 | 卡住 | 100 s 后位置 | Range 跳读 |
|---|---|---|---|---|
| 参考播放器 dll + 其选项（无 stream-buffer） | 3.0 s | 58.5 s | 39 s | 116 |
| 32 MiB（旧修复） | 2.1 s | 36.5 s | 62 s | 83 |
| 256 MiB | 7.0 s | 0 | 94 s | 0 |
| **音频双连接 + 16 MiB** | **2.0 s** | **0** | **97 s** | 2+2 |

参考播放器同样卡，只是走走停停；dll 版本无关。加大缓冲只是把上限后移且首帧变慢，故改为音频双连接（`docs/protocol.md §5.1`）。双连接下 6247 拖到 120 / 20 / 160 s 均 0.5 s 内恢复，68285 起播 1.5 s、拖动无卡顿。

> 已修复（与 68285 故障无关）：`demuxer-lavf-o=reconnect=...` 曾在 mpv 日志里报 `Could not set AVOption reconnect='1'`——`reconnect*` 是 FFmpeg **流/协议层**选项，放在 demuxer 层不会生效（反编译出的参考播放器也这么写）。现改为 `stream-lavf-o`，实测打开同一媒体时不再报该错，见 `docs/protocol.md §5.2`。

其它线索：

- `code="end_file_eof_early"`：`reason=eof` 但 `time_pos << duration`，通常是连接中断。
- `stage="playback-info"` + `code="playback_info_failed"`：PlaybackInfo 请求失败，看 `message` 里的服务器错误。
- `stage="url-build"` + `code="no_direct_source"`：服务器没给任何可用源。
- 主壳「技术详情」出现 `type 'Null' is not a subtype of type 'String' in type cast`：PlaybackInfo JSON 解析失败，需抓原始响应比对字段类型。

## 4. 对照实验（推荐顺序）

1. 找一部能正常播放的同类型片（例如同为杜比视界 4K），分别复现并各存一份 `diagnostic_*.log`。
2. 逐项对比两份 `load_started` 快照：`container`、`video`（含 `fields_present`）、`display_kind`、`hwdec`、`url_path`、`static`、`play_method`。
3. 每次只改一个变量重试：先在播放器控制栏点 HW/SW 切换解码器（即时生效，最快排除解码因素）；再从 0 秒播放（排除断点续播的 `start=+X`）；必要时在「设置 → 播放器」关掉「杜比视界软解修正颜色」；最后开「播放器日志」取全量 mpv 输出。
4. 差异最大的那一项即为根因方向；把两份脱敏日志与 Emby 媒体信息一起提交。

## 5. 已知不做的事

- 不提供转码回退（`docs/protocol.md §5.1`）。
- 诊断日志只为定位，不改变播放行为；加载看门狗只发提示，不会替用户重载或退出播放器。
