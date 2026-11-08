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

## 3. 用日志区分三类根因

| 根因 | 日志里的组合 | 下一步 |
|---|---|---|
| **A. 杜比视界软解** | `display_kind="Dolby Vision"` + `dovi_software_decode=true` + `hwdec="no"` + `video.Height>=2160` + `code="load_timeout"` / `"buffer_timeout"` | 在「设置 → 播放器」关掉「杜比视界软解修正颜色」再播；能播即证实。若 `video.fields_present` 里**没有 `DvProfile`**，说明主壳 `MediaStream` 模型丢了该字段，播放器只能靠 `VideoRange` / `Profile` 判定 |
| **B. 直连形态 / 权限** | `static=true` + mpv 警告 `HTTP error 403` / `404` / `Failed to open`；`url_path` 为 `stream.` 或 `stream.mp4` 但 `container=mkv\|ts\|iso`；`play_method=DirectStream`、`url_host` 不是 Emby 主机；Emby 媒体信息里 `RequiresOpening=true` 或为 ISO / BDMV 原盘 | 检查账号「允许媒体下载 / 原始文件访问」权限、原始文件是否在线、是否原盘或多部分；把 `url` 里的 `***` 换回真实令牌后用 `curl -I` 看状态码 |
| **C. 解码 / 容器能力** | `format not recognized` / `moov atom not found` / `Invalid data` / `Unsupported codec`；`attempt=1..5` + `code="end_file_error"`，最后 `code="load_failed_giveup"` + `mpv_error` | 用外部 mpv 打开同一 URL 复现；记录视频/音频编码组合（HEVC DV Profile 7、TrueHD、DTS-HD、PGS、ISO/BDMV） |

其它线索：

- `code="end_file_eof_early"`：`reason=eof` 但 `time_pos << duration`，通常是连接中断。
- `stage="playback-info"` + `code="playback_info_failed"`：PlaybackInfo 请求失败，看 `message` 里的服务器错误。
- `stage="url-build"` + `code="no_direct_source"`：服务器没给任何可用源。
- 主壳「技术详情」出现 `type 'Null' is not a subtype of type 'String' in type cast`：PlaybackInfo JSON 解析失败，需抓原始响应比对字段类型。

## 4. 对照实验（推荐顺序）

1. 找一部能正常播放的同类型片（例如同为杜比视界 4K），分别复现并各存一份 `diagnostic_*.log`。
2. 逐项对比两份 `load_started` 快照：`container`、`video`（含 `fields_present`）、`display_kind`、`hwdec`、`url_path`、`static`、`play_method`。
3. 每次只改一个变量重试：先关「杜比视界软解修正颜色」；再从 0 秒播放（排除断点续播的 `start=+X`）；最后开「播放器日志」取全量 mpv 输出。
4. 差异最大的那一项即为根因方向；把两份脱敏日志与 Emby 媒体信息一起提交。

## 5. 已知不做的事

- 不提供转码回退（`docs/protocol.md §5.1`）。
- 诊断日志只为定位，不改变播放行为；加载看门狗只发提示，不会替用户重载或退出播放器。
