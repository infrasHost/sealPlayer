# sealPlayer IPC 协议契约

主壳 (Flutter/Dart) 与播放器子进程 (Qt6+libmpv/C++) 之间的通信契约。两端实现必须严格遵守本文档。

版本: v2

---

## 1. 进程启动

主壳以命令行参数拉起播放器子进程:

```
sealPlayer-player.exe --playbackData <加密负载文件的绝对路径> --deviceId <稳定设备ID>
```

- 负载文件写入系统临时目录 (如 `%TEMP%\sealPlayer\<uuid>.bin`)。
- 子进程读取并解密后应立即删除该文件 (避免明文/密文残留)。
- `--deviceId` 传入解密所需的 HKDF salt。deviceId 本身不是要保护的机密 (要保护的是
  accessToken/api_key),而密钥派生需要在解密**之前**拿到它,故经命令行传入。解密后应校验其与
  payload 内 `playerConfig.deviceId` 一致。
- 若 `--playbackData` / `--deviceId` 缺失、文件不存在、解密失败、或校验不过,子进程以非零退出码退出
  并向 stderr 打印原因。

---

## 2. 加密负载 (Encrypted Payload)

### 2.1 算法

- **AES-256-CBC** + PKCS7 padding。
- Key: 32 字节。派生方式: `HKDF-SHA256(masterKey, salt=deviceId, info="sealPlayer-payload-v1")`。
  - `masterKey`: 两端硬编码的同一 32 字节 app 密钥。
  - `deviceId`: 来自 playerConfig,作为 salt。
  - 说明: 此方案目的是避免 accessToken / api_key 明文落盘,**不是抗逆向**。后续可加固。
- IV: 每次随机生成 16 字节。

### 2.2 文件封装格式

负载文件内容是一个 UTF-8 JSON 文本:

```json
{
  "version": 1,
  "algorithm": "AES-256-CBC",
  "iv": "<base64, 16 字节>",
  "data": "<base64, 密文>"
}
```

校验规则 (任一不满足即报错退出):
- `version == 1`
- `algorithm == "AES-256-CBC"`
- `iv` base64 解码后长度 == 16
- `data` 可 base64 解码且解密成功
- 解密后是合法 JSON 且含 `playerConfig` 与 `playbackData` 两个对象

### 2.3 明文负载结构

```json
{
  "playerConfig": {
    "embyServerUrl": "https://emby.example.com:8096",
    "embyUserId": "<user guid>",
    "accessToken": "<access token>",
    "deviceId": "<稳定唯一设备ID>"
  },
  "playbackData": {
    "ItemId": "<item guid>",
    "MediaSourceId": "<media source id>",
    "MediaSources": [ /* MediaSourceInfo[] — 来自 PlaybackInfo 响应 */ ],
    "PlaySessionId": "<play session id>",
    "StartPositionTicks": 0,
    "PrimaryImageItemId": "<item guid, 可选>",
    "ParentBackdropItemId": "<item guid, 可选>",
    "Title": "<显示标题, 可选>"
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
    "introStartSeconds": 60.0,
    "introEndSeconds": 120.0,
    "httpProxy": "",
    "ignoreCertificateErrors": false,
    "language": "zh_CN",
    "extraMpvOptions": {
      "volume-max": "130"
    }
  }
}
```

- `playerConfig` 用 camelCase (自定义)。
- `playbackData` 内的字段沿用 Emby 的 PascalCase,直接透传 PlaybackInfo 结果,减少转换。
- `playbackOptions` 使用 camelCase；旧负载缺少此对象时播放器采用本文默认值。
- Ticks 单位: 100 纳秒 (秒 × 10,000,000),与 Emby 一致。

### 2.4 `playbackOptions` 约束

| 字段 | 类型 / 允许值 | 默认值 | 说明 |
|---|---|---|---|
| `hardwareDecode` | `auto-safe` / `auto-copy-safe` / `d3d11va-copy` / `no` | `auto-safe` | 安全硬解预设 |
| `rendererPreset` | `balanced` / `quality` / `compatibility` | `balanced` | 映射为受控的缩放、色度缩放和去色带选项 |
| `startFullscreen` | bool | `false` | 播放器窗口启动后全屏 |
| `seekForwardSeconds` / `seekBackwardSeconds` | 1–300 | `10` | 快进 / 快退步长 |
| `holdSpeed` | 1.0–8.0 | `2.0` | 右键长按倍速，松开恢复 |
| `cacheMegabytes` | 0–4096 | `150` | 0 表示关闭 mpv 缓存 |
| `cacheSeconds` | 0–3600 | `30` | 缓存时长 |
| `forceStereo` | bool | `false` | 设为 `audio-channels=stereo` |
| `stretchImageSubtitles` | bool | `false` | 图形字幕缩放到画面 |
| `subtitleFontSize` | 20–100 | `40` | mpv 字幕字号 |
| `subtitleBorderSize` | 0–12 | `2` | mpv 字幕描边 |
| `preferredAudioLanguage` / `preferredSubtitleLanguage` | ISO 语言代码字符串 | 空 / `zh` | 映射 `alang` / `slang` |
| `initialAudioStreamIndex` | Emby stream index 或 null | 媒体源默认音轨 | 初始音轨 |
| `initialSubtitleStreamIndex` | Emby stream index 或 null | 关闭 | 主字幕 |
| `initialSecondarySubtitleStreamIndex` | Emby stream index 或 null | 关闭 | 次字幕；与主字幕独立 |
| `autoSkipIntro` | bool | `false` | 是否启用片头自动跳过 |
| `introStartSeconds` / `introEndSeconds` | double 或 null | 无 | 由详情中的 Emby `IntroStart` / `IntroEnd` 章节标记生成，区间为 `[start, end)` |
| `httpProxy` | 空或 HTTP URL | 空 | 仅 HTTP 代理 |
| `ignoreCertificateErrors` | bool | `false` | 映射 `tls-verify=no`；主壳必须先显示安全警告 |
| `language` | `zh_CN` / `en_US` / 系统区域名 | 系统 | 选择 Qt 翻译资源 |
| `extraMpvOptions` | JSON object | `{}` | 已在 Flutter 过滤，播放器仍会二次拦截 |

`vo=libmpv` 是不可变协议设置。自定义参数不得覆盖结构化的渲染、硬解、缓存、字幕、语言、代理或证书选项，也不得设置认证 header、Cookie、脚本/配置注入、IPC、输入命令或日志文件。非法键和值会被播放器静默忽略。

---

## 3. 事件回传 (Player → Shell, via stdout)

播放器子进程通过注入 mpv 的 lua 脚本 (`scripts/reporter.lua`) 向 **stdout 逐行**输出事件。

### 3.1 行格式

```
HILLS_MPV_EVENT:<单行紧凑 JSON>\n
```

- 前缀固定为 `HILLS_MPV_EVENT:` (沿用参考实现,便于对拍)。
- 前缀之后是一行 JSON,含 `event` 字段标识类型。
- 主壳按行读取 stdout,匹配前缀的行才解析;其余 stdout 行 (mpv 日志等) 忽略或转调试日志。

### 3.2 事件类型

| event | 触发时机 | 字段 |
|---|---|---|
| `start-file` | 开始加载文件 | `playlist_entry_id`, `playlist_pos` |
| `file-loaded` | 文件加载完成 | `playlist_pos`, `time_pos`, `media_title`, `path` |
| `seek` | 用户跳转 | `playlist_pos`, `time_pos` |
| `end-file` | 文件结束 | `playlist_entry_id`, `playlist_pos`, `reason`, `time_pos` |
| `time-pos` | 播放位置变化 (观察属性) | `playlist_pos`, `time_pos` |
| `pause` | 暂停状态变化 | `playlist_pos`, `paused` (bool) |
| `speed` | 倍速变化 | `playlist_pos`, `speed` |
| `audio-track` | 音轨切换完成 | `emby_index` (Emby stream index) |
| `subtitle-track` | 主字幕切换完成 | `emby_index`；`-1` 表示关闭 |
| `secondary-subtitle-track` | 次字幕切换完成 | `emby_index`；`-1` 表示关闭 |

`end-file` 的 `reason` 取 mpv 语义: `eof` (正常播完) / `stop` (手动停止) / `quit` / `error` / `redirect`。

`time_pos` 单位为秒 (double)。主壳换算 ticks 时 `PositionTicks = round(time_pos * 1e7)`。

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

`PlaySessionId` 从 PlaybackInfo 响应一路带到所有上报调用。

---

## 5. 未来扩展 (预留, 首期不实现)

- 反向控制通道 (Shell → Player): 目前靠子进程独立 UI 控制;后续如需主壳控制播放,可加 stdin 命令或本地 socket。
- 其他播放器能力应通过新的结构化字段扩展，不得复用或覆盖认证与事件协议选项。
