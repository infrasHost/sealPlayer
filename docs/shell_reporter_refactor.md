# ShellReporter 收口计划（修订版）

> 目标：把 `HILLS_MPV_EVENT:` stdout 协议收口到单一 C++ 写者 `ShellReporter`，
> 退役 `scripts/reporter.lua`，给 `time-pos` 加 100ms 节流；同时删除外部播放器功能，
> 并在媒体详情页补「复制媒体直链」。
> 分三个 PR 落地，每步可独立验证与回滚。本文是设计与验收口径，改两端时同步更新
> `docs/protocol.md`。

## 0. 为什么做 / 为什么改原计划

**真实收益**（与「隐藏协议」无关）：

1. 协议目前分散在**三处写者**：`scripts/reporter.lua`（7 类原始 mpv 事件）、
   `playback_contract.cpp` 的 5 个 `*EventLine` 纯函数（经 `PlaybackSession::writeStdoutLine`）、
   `PlaybackSession::reportWindow` 内联手拼。加字段要改多处，易漂移。
2. 去掉明文 Lua 脚本：性能开销、且发行包里的脚本可被随手改写。
   （注意：换成 C++ **不等于隐藏协议**——前缀与字段名仍是 exe 里的明文字符串，
   本计划不承诺保密性。）
3. `time-pos` 从每次属性变化降到 ~10Hz，减轻 stdout 管道压力；
   历史 bug「起播卡在未响应」就是管道写满导致的。
4. 消除 Lua（mpv 线程）与 C++（GUI 线程）无锁共写同一 stdout FD 的竞态。
5. 去掉 `MpvPlayer::handleMpvEvent` 与 Lua 对同一批事件的重复监听。

**原《ShellReporter 重构计划》的事实错误**（照抄会静默出错）：

| 原计划 | 事实 |
|---|---|
| `end-file.reason` 写 mpv 数值码 | 现状是**字符串** `eof/stop/quit/error/redirect`；`player_events.dart` 用 `_asString`，`playback_reporter.dart` 判 `reason=='error'`。写 int → `reason` 变 null → 播放失败不再上报 Failed |
| `end-file.error` 写 `mpv_error_string` | 方向对，但必须是**字符串**、键名 `error`、为 0 时省略 |
| 提到 `start-file.reason` | **不存在**该字段 |
| `playlist_pos` 一套优先级 | **两套**：`start-file`/`end-file` 是 `playlist-playing-pos` 优先；其余 5 类是 `playlist-pos` 优先 |
| 「12 类事件」 | **15 类**（`trackEventLine` 参数化出 3 类 track 事件） |
| 「现状所有 report* 同在 GUI 线程」 | 不实：Lua 在 mpv 线程、C++ 在 GUI 线程，单写者是改造**之后**才成立 |
| CMake 复制规则在 178-185 行 | 当前在 189-196 行（旧快照差 11 行） |
| 「全文 grep reporter.lua 归零」 | 漏了外部播放器这条消费者；不删外部播放器就物理删 lua 会让 Flutter 构建与打包失败 |
| 新增 `ShellReporter` 只需加文件 | `CMakeLists.txt` 主目标与测试目标**都是显式列表**，两处都要登记 |
| 持有 `QIODevice*`（默认 stdout） | stdout 是 `FILE*`，Qt 无内置包装，`QIODevice::flush()` 对 `QBuffer` 不可用；改用可注入 `Writer = std::function<void(const QByteArray&)>` |
| 「可用对拍脚本核对」 | 仓库原本**没有**对拍脚本，需新建 |
| 「5 个编码器都被测试覆盖」 | 实际 4/5，`settingsChangedEventLine` 零覆盖 |
| 节流只需「待发值定时 flush」 | **漏了**：写任何非 `time-pos` 事件前必须先 flush 待发位置，否则 `end-file` 之后补发旧位置会让 PositionTicks 时序倒挂 |

其它：`reportWindow` 的 `width<=0||height<=0` 早退与 `Main.qml` 的 600ms 防抖 /
全屏最小化过滤必须保留；`docs/protocol.md` §4 的「time-pos 节流 ~10s」是主壳→Emby
上报，与新增的 stdout 100ms 行率是两层，文档已区分。

## 1. 目标架构

```
mpv 内核
  ├─ MpvPlayer (GUI 线程)  ── 原始事件 → ShellReporter::reportXxx
  └─ PlaybackSession (GUI 线程) ── 应用级事件 → ShellReporter::reportXxx
                                        │
                          ShellReporter（唯一写者，GUI 线程）
                          - playback_contract: 纯函数编码器 + wrapEvent
                          - ShellReporter: IO + 节流 + flush 排序
                                        │
                              stdout 单通道 → 主壳 Dart 解析
```

- `playback_contract` 仍是**纯编码层**（不碰 IO、可单测）；`wrapEvent()` 是前缀 /
  Compact JSON / `'\n'` 的唯一定义。
- `ShellReporter` 只做 IO 与节流，不拼 JSON；`Writer` 可注入，默认
  `fwrite(stdout) + fflush(stdout)`，与旧 `writeStdoutLine` 逐字节一致。
- 节流**不用 QTimer**：窗口内只保留最新的 `time-pos`，窗口关闭后的下一个
  `time-pos`、任何其它事件（`emitLine` 前置 flush）、或析构都会把待发值写出。
  少一个定时器依赖，行为在无事件循环的 `QTEST_APPLESS_MAIN` 下也可测。

## 2. 15 类事件规格（与改造前逐字段等价）

省略规则：Lua `utils.format_json` 对 nil 省略 ↔ C++「不 insert 该 key」。

| event | 键（类型） | 要点 |
|---|---|---|
| `start-file` | `playlist_entry_id`(int, 可省)、`playlist_pos`(int) | 无 `reason`；A 组 pos |
| `file-loaded` | `playlist_pos`(int)、`time_pos`(double)、`media_title`/`path`(str) | 四键恒存在；B 组 pos |
| `seek` | `playlist_pos`(int)、`time_pos`(double) | C++ 新增 `MPV_EVENT_SEEK` case |
| `end-file` | `playlist_entry_id`(int)、`playlist_pos`(int)、`reason`(**string**)、`error`(**string，仅非 0**)、`time_pos`(double) | A 组 pos；`endFileReasonString()` 映射 0/2/3/4/5 → eof/stop/quit/error/redirect，未知 → unknown |
| `time-pos` | `playlist_pos`(int)、`time_pos`(double) | **节流 100ms** |
| `pause` / `speed` | `paused`(bool) / `speed`(double) + `playlist_pos` | 属性变化 |
| `audio-track` / `subtitle-track` / `secondary-subtitle-track` | `emby_index`(int) | `trackEventLine(eventName, idx)` 参数化 |
| `item-changed` / `settings-changed` / `route-changed` / `window-changed` / `playback-error` | 见 `docs/protocol.md` §3.2/§3.3 | 现有编码器保持不变 |

`playlist_pos`：**A 组**（`start-file`/`end-file`）`playlist-playing-pos` 优先、
`readPlaylistPos()` 回退；**B 组**（其余 5 类）`playlist-pos`（≥0）优先、
`playlist-playing-pos` 回退，最终默认 `-1`。`playlist_entry_id` 无效时省略键而非写 `-1`。

## 3. 三个 PR

### PR1 — 对拍工具 + 脚手架（零行为变更）
- 新增 `app/tool/event_parity.dart`（`--record` / `--compare` / `--watch`，
  `--compare --enforce-rate` 只在 PR3 用）、`tool/record_lua_baseline.py`、
  `app/tool/parity/{live_baseline.jsonl,unit_baseline.json,README.md}`。
  **切分支后第一件事就是录基线**，再动代码。
- `playback_contract` 新增 `wrapEvent` / 7 个原始事件编码器 /
  `windowChangedEventLine` / `endFileReasonString`；现有 5 个 `*EventLine` 改走
  `wrapEvent`（输出字节不变）。不动 `redactUrl` / `urlSummary` / `videoDiagnostics`。
- 新增 `shell_reporter.{h,cpp}`（**本 PR 不接线**）。
- `CMakeLists.txt` 主目标与测试目标两处登记；把 `unit_baseline.json` 复制到测试 exe 目录。
- `playback_contract_test.cpp` 追加 golden 对拍、7 类编码器、
  `settingsChangedEventLine` 补覆盖、reason 映射、`ShellReporter` 注入 Writer /
  flush 排序 / 节流 / 析构 flush 用例。
- 本文与 `docs/protocol.md` §3.4。
- **不动** `scripts/reporter.lua`、CMake 复制规则、`package.sh` 校验、
  `main.cpp` / `PlaybackSession` / `MpvPlayer` 的注入链。
- 门：`dart analyze` → `flutter test` → CTest 2/2 → qmllint →
  `tool/package.sh` PACKAGE OK → `event_parity --compare` 对未改动实现自检 `PARITY_OK`。

### PR2 — 删外部播放器 + 复制媒体直链
- 整文件删 `app/lib/player/external_player.dart`、`app/tool/external_mpv_smoke.dart`、
  `app/test/external_player_test.dart`；清理偏好字段、状态注入、
  `PlaybackService.playExternal` / `_streamUrl`、`PlayerProcess.external`、
  设置页分区（**同步重编号 `groupRanges` 与 `_sectionKeys`**）、详情页按钮、
  `win32_registry` 依赖与 Flutter asset、11 个 ARB key 与生成文件、相关测试与文档。
- `playback_service_test.dart` 里「永不转码 + Static 兜底」用例**不能删**，改写成
  `playPrepared` 捕获 `StartupPayload` 断言。
- 详情页「更多」菜单加第三项「复制媒体直链」：把 `runTimeTicks` 门控移进菜单内部，
  用 `EmbyClient.buildStreamUrl()` 同步取直链（**不发网络请求**）、写剪贴板、
  只给固定文案轻提示；链接绝不进日志 / SnackBar / UI 回显（含 `api_key`，等同账号令牌）。
- **保留** `scripts/reporter.lua` 本体、CMake POST_BUILD、`package.sh` 校验：
  内置播放器仍依赖，PR3 才删。
- 门：同上 + `flutter gen-l10n` + 真启动冒烟 + `event_parity --compare` = `PARITY_OK`
  + 人工点一次复制菜单。

### PR3 — 接线收口（删 Lua、节流、文档）
- `PlaybackSession` 持有 `ShellReporter`；7 个 `writeStdoutLine` 调用点改 `reportXxx`，
  删 `writeStdoutLine` 与 `reportWindow` 手拼。
- `MpvPlayer` 删 `loadReporterScript`、加 `setShellReporter`，
  `handleMpvEvent` 增 `START_FILE` / `SEEK` case 与 `readPlaylistPos()` 两套辅助；
  确认这两个事件确实投递（必要时 `mpv_request_event`）。
- `main.cpp` 删 `reporterScriptPath()`；CMake 删 POST_BUILD；
  **同一原子提交**删 `scripts/reporter.lua` 与 `package.sh` 的 lua 行（拆开会出现
  7 类原始事件全丢的断点窗口）。
- `docs/protocol.md` §3 改为「由 C++ `ShellReporter` 在 GUI 线程统一输出」，
  去掉 lua 专属措辞；`player_events.dart` 只改注释。
- 门：全量验证 + `event_parity --compare --enforce-rate` = `PARITY_OK` +
  全库 grep `reporter.lua` / `loadReporterScript` / `reporterScriptPath` 归零 +
  真启动冒烟 + **人工冒烟清单**（暂停/拖动/调速/切轨/字幕样式/切线路/窗口/坏 URL/
  自动连播/`time-pos` 行率/关闭无崩溃） + `package.sh` PACKAGE OK 且
  `dist/player/scripts/` 下无 lua。

## 4. 顺序依赖

- **基线必须在 PR1 录**：`live_baseline` / `unit_baseline` 描述改造前 Lua + C++ 现状。
  PR3 后 Lua 没了、行率变了，再也产不出改造前样本，那时录等于用改造后实现给自己当基线。
- **删 Lua 只能放 PR3**：`PlaybackSession` 仍在 `loadReporterScript`，
  PR2 只删 Flutter asset 声明。提前删会让 7 类原始事件全丢、播放会话直接失效。
- PR2 全在 `app/` + 文档，PR3 全在 `player/` + docs；唯一交叉点是 `reporter.lua`。

## 5. 验收标准（Definition of Done）

1. 仓库内无 `scripts/reporter.lua`；CMake 无复制规则；`package.sh` 无 lua 校验；
   全文 grep `reporter.lua` / `loadReporterScript` / `reporterScriptPath` /
   `m_reporterScriptPath` / `writeStdoutLine` 归零。
2. `dart analyze`、`flutter test`、CTest 2/2、qmllint 全绿；`tool/package.sh` PACKAGE OK。
3. `event_parity --compare --enforce-rate` = `PARITY_OK`；`time-pos` 行率 ≤ ~10Hz。
4. 主壳收到的 15 类事件与改造前逐字段等价（对拍 + 人工冒烟清单）。
5. `docs/protocol.md` §3 准确描述单一 C++ 写者，并区分 100ms 与 10s 两层节流。

## 6. 实施状态与两处偏离

PR1 / PR2 / PR3 均已落地（分支 `refactor/shell-reporter-parity`）。验收第 1 条的
「grep 归零」现在按**代码与构建配置**口径执行：`player/src/`、`player/CMakeLists.txt`、
`tool/package.sh`、`app/lib/` 中已无 `reporter.lua` / `loadReporterScript` /
`reporterScriptPath` / `m_reporterScriptPath` / `writeStdoutLine`。本设计文档、
`tool/record_lua_baseline.py`（一次性历史录制器）、`app/tool/parity/unit_baseline.json`
的 `source` 字段仍保留旧文件名作为**基线出处**，属于有意保留的历史信息。

两处与原设计的偏离：

1. **节流不用 `QTimer`**。`QTEST_APPLESS_MAIN` 下 `QTimer::singleShot` 会报
   `QBasicTimer can only be used with threads started with QThread` 且不触发。改为
   「窗口内只留最新值；窗口关闭后的下一个 `time-pos`、任何其它事件（`emitLine()`
   前置 flush）或析构时补发」，行为更确定，也不依赖事件循环。
2. **对拍允许 JSON 数字子类型互换**。基线是 Lua 采的，某些 `time_pos` 恰好是整数；
   C++ 在稍晚的时刻读到小数。JSON 只有一种数字类型、主壳 `_asDouble` 也一视同仁，
   故比对时把 `int` / `num` 统一成 `number`。字符串 / 布尔 / 对象 / 数组 / 键集合
   仍严格比对，`reason` 误写成整数照样会被 `FIELD_SHAPE_MISMATCH` 抓到。
