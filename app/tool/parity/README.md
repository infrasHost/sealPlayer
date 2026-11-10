# event_parity —— 播放器 stdout 事件对拍工具

## 这个工具是干什么的（大白话）

主壳（Flutter 壳）靠一根管子读播放器子进程写出来的 `HILLS_MPV_EVENT:` 行。
问题是：主壳的解析**特别宽容**——某个字段写错了、类型变了、甚至整个字段丢了，
它都不会崩、不会报错，只是悄悄失效（比如进度上报没了、暂停状态丢了、换集不生效）。

这种「静默失效」最坑人：改造完播放器，界面看着正常，功能其实已经坏了，肉眼看不出来。

所以这个工具干的事很简单：

1. **改造前**，用 `--record` 跑一次真实启动，把「播放器应该吐出哪些事件、每个事件
   有哪些字段、字段是什么类型、几个关键字段的值是多少」记成一份**基线（标准答案）**。
2. **改造后**（把 Lua 脚本换成 C++ 单一写者、给 `time-pos` 加 100ms 节流），
   用 `--compare` 再跑一次同样的场景，自动和基线比对。字段漂移、事件顺序变了、
   `time-pos` 没节流到位，都会报出来。
3. `--watch` 是给人看的：只把归一化后的事件流打印出来，不碰基线。

它复用了 `player_playlist_smoke.dart` 的两集连播场景（本地 Range 服务 `/clip.mp4`
+ 假 Emby），能稳定产出 `start-file → file-loaded → item-changed → file-loaded → end-file`
这套骨架，所以两次运行有可比性。

> 重要：监听播放器 stdout 的订阅**绝不能 `pause()`**。暂停会让播放器的 stdout
> 管道写满、窗口未响应（历史踩过的坑）。工具里始终全速消费，绝不停订阅。

## 三个模式

在 `app/` 目录下运行（和现有 `tool/` 一致）。Windows Git Bash 下 exe 路径要用
`cygpath -w` 转成 Windows 反斜杠路径；媒体文件用 `.claude/tmp/clip4s.mp4`：

```bash
cd app

# exe 与媒体都用 cygpath -w 转成 Windows 路径（工具按绝对路径读取）
EXE="$(cygpath -w /d/Git/sealPlayer/dist/player/sealPlayer-player.exe)"
CLIP="$(cygpath -w /d/Git/sealPlayer/.claude/tmp/clip4s.mp4)"
# 也可以用未打包的构建产物：
# EXE="$(cygpath -w /d/Git/sealPlayer/player/build/Release/sealPlayer-player.exe)"

# 1) 改造前：录基线（唯一会写基线文件的模式）
dart run tool/event_parity.dart --record  "$EXE" "$CLIP"

# 2) 日常验证：只读基线、自动比对。全部通过打印 PARITY_OK（退出码 0）
#    当前实现已上线 100ms 节流，正常应带 --enforce-rate；
#    只有回到改造前（高频 stdout）的旧 exe 才用不带开关的普通形式。
dart run tool/event_parity.dart --compare "$EXE" "$CLIP" --enforce-rate
# dart run tool/event_parity.dart --compare "$EXE" "$CLIP"

# 3) 人肉观察：打印归一化事件流，不读写基线，退出码 0
dart run tool/event_parity.dart --watch   "$EXE" "$CLIP"
```

- 参数个数/模式不对：打印 usage，`exitCode=64`。
- `--compare` 失败：逐条打印 `PARITY_FAILED <分类> <详情>`（如
  `FIELD_SHAPE_MISMATCH`、`MISSING_EVENT`、`AMBIENT_MISMATCH`、`TIMEPOS_RATE` …），
  `exitCode=1`。
- 超时默认 60 秒，可用 `PARITY_TIMEOUT=120` 覆盖（秒）。

## 基线文件

路径：`app/tool/parity/live_baseline.jsonl`（用 `Platform.script` 定位，**不依赖 cwd**）。

它**只有一行**，是一整个 JSON 对象（不是一行一个事件）：

```json
{
  "version": 1,
  "core": [ <norm>, ... ],
  "ambient": { "<event>": <norm>, ... },
  "time_pos": <norm>,
  "notes": "..."
}
```

`<norm>` 长这样：

```json
{
  "event": "file-loaded",
  "shape": { "event": "string", "playlist_pos": "int", "time_pos": "num", ... },
  "values": { "event": "file-loaded", "reason": "eof", ... }
}
```

- `shape`：事件里**所有 key → JSON 类型**（`num`/`int`/`bool`/`string`/`object`/
  `array`/`null`），key 排序后输出。这是「字段存在性 + 类型」的指纹，字段被删、
  改名、类型写错都会被它抓到。注意 Dart 里 `int` 也是 `num`，判定统一按「值是 int
  就记 int」，保证前后两侧口径一致；**比对时**再把 `int` 与 `num` 统一成 `number`
  （JSON 只有一种数字类型，主壳 `_asDouble` 也一视同仁）。基线里某个 `time_pos`
  恰好是整数、C++ 读到小数属正常时序差异，不该报假阳性；字符串 / 布尔 /
  对象 / 数组 / 键集合仍严格比对，所以 `reason` 被误写成整数一样会被抓到。
- `values`：只保留**语义字段**的原值做精确比对：`event`、`reason`、`paused`、
  `code`、`stage`、`display_kind`、`play_method`、`error`（存在才写）。
- 所有写进基线的值都先**脱敏**：`api_key=` / `token=` / `X-Emby-Token` /
  `Bearer` 等替换成 `***`，`PlaySessionId` / `DeviceId` 只留前 4 位，URL 里的
  `host:port` 做占位。`--record` 写盘前还会再自检一遍：只要内容里还残留明文
  `api_key=` 值或 `:端口` 形态的本地地址，就**拒绝写入**并报错。基线里绝不会出现
  真实 token 或本地端口。

### 什么时候允许重录（`--record`）

**只有一种情况可以重录**：改协议 / 改造播放器**之前**，而且你已经确认当前这份实现
就是「标准答案」（人工冒烟清单全过、事件字段符合 `docs/protocol.md`）。

改造之后**绝对不要**重录。重录会用「改造后的实现」覆盖标准答案，等于把可能的错误
也一起认成正确，对拍就失去意义了。若确实要改协议字段，正确顺序是：先在旧实现上
确认无误 → 重录基线 → 再改实现 → 用 `--compare` 验证新实现对齐这份新基线。

基线文件请纳入版本管理，别手改。

## 归一化与分类规则

采集时只保留 `HILLS_MPV_EVENT:` 前缀的行，`jsonDecode` 后必须是
`Map<String, dynamic>`；坏行记一条 `PARSE_ERROR`（`--compare` 时视为失败）。
stderr 只转发、不入库。每行都记 `DateTime.now()` 时间戳，供算行率用。

事件按名字分三类：

- **core（严格有序）**：`start-file`、`file-loaded`、`seek`、`end-file`、
  `item-changed`。按出现顺序组成列表，逐位置比 event 名 / shape / values。
  长度或顺序不符分别报 `MISSING_EVENT` / `EXTRA_EVENT` / `ORDER_MISMATCH`；
  某位置字段不符报 `FIELD_SHAPE_MISMATCH idx=<i> event=<名> field=<key>`。
- **time-pos（单独处理）**：见下一节。
- **ambient（其余全部）**：`pause`、`speed`、`window-changed`、
  `settings-changed`、`route-changed`、`audio-track`、`subtitle-track`、
  `secondary-subtitle-track`、`playback-error` 等。按 event 名聚成 map，**每个只保留
  首次出现的 norm**；比较只要求「key 集合相同 + 每个 norm 相同」，**不比次数、不比顺序**。
  （窗口几何、防抖设置这类环境事件两次运行次数本来就可能不同，比次数必然假阳性。）

易变字段（`time_pos`/`speed`/`duration`、`playlist_pos`/`playlist_entry_id`/
`emby_index`/`attempt`/`max_attempts`/`run_time_ticks`/`elapsed_ms`/`x`/`y`/
`width`/`height`、`play_session_id`/`item_id`/`media_source_id`/`device_id`、
`media_title`/`path`）只进 `shape`（存在性 + 类型），**值不写进 `values`**：
它们随运行变化，固化进基线只会制造假阳性。其余字段（`url`/`url_host`/`url_path`/
`message`/`mpv_error`/`settings` 等）按真实 JSON 类型记入 `shape`，含
`url`/`token`/`key`/`message` 的 key 先脱敏。

## 为什么不做朴素逐行 diff

因为这次改造的核心变化之一，就是**给 `time-pos` 加 100ms 节流**：改造前 `time-pos`
高频刷屏，改造后行数骤降。如果拿两次采集逐行对齐 diff，光 `time-pos` 数量对不上
就会全线飘红，真正的字段漂移反而被淹没。

所以工具按语义分流：`core` 比顺序和字段、`ambient` 只比「出现过哪些事件、长什么样」、
`time-pos` 单独比形状 + 行率。次数差异被有意忽略，只有「字段/类型/顺序/关键值」的
变化才算问题。

## time-pos 行率断言的用意

节流改造最怕「改了个寂寞」：看着代码加了节流，实际还在每帧刷 `time-pos`。
加 `--enforce-rate` 后，用采集时间戳算出「首个 `file-loaded` → 最后一次采集」
的墙钟时长 `T` 毫秒，断言：

```
count(time-pos) <= (T / 100).ceil() + 2
```

即 100ms 最多一行，再留 2 行余量。超了就报
`PARITY_FAILED TIMEPOS_RATE count=<n> budget=<b>`。

**为什么行率断言是单独开关**：PR1 / PR2 的验证门也会跑 `--compare`，但那时
100ms 节流还没上线，stdout 本来就是高频的，拿未来的标准去卡旧实现必然误报。
普通 `--compare` 只做字段/顺序/形状比对；**PR3 节流上线之后**日常验证一律用
`--compare ... --enforce-rate` 追加行率校验（当前仓库即此状态）。

无论哪个模式都会检查：本次至少有 1 行 `time-pos`（否则 `TIMEPOS_MISSING`）、
所有 `time-pos` 都落在「首个 `file-loaded` 之后」、其 norm 与基线 `time_pos`
一致（否则 `TIMEPOS_SHAPE`）。注意两集连播时最后一集是播完直接退出、不发自己的
`end-file`，所以播放窗口不能用 `end-file` 收尾来定义。

`--record` 与 `--watch` 都不施行行率断言。

## 人工冒烟清单（必须人工点）

> WorkBuddy 环境**禁止 UI Automation**，工具无法代替人去点播放器界面。下面这些场景
> 覆盖不到自动化骨架，重构完成后请逐项人工过一遍，确认没有静默失效：

- [ ] **暂停 / 恢复**：控制栏点暂停再继续，看 `pause` 事件与 Emby 进度是否停/续。
- [ ] **拖动进度条**：seek 到中部、片头、片尾，看 `seek` 事件与位置是否跟着变。
- [ ] **调速**：切 0.5× / 1× / 2×，看 `speed` 事件与实际上报。
- [ ] **切音轨**：多音轨片源切轨，看 `audio-track` 的 `emby_index` 是否正确。
- [ ] **切主字幕 / 次字幕**：开关字幕、切 `-1`（关闭），看
      `subtitle-track` / `secondary-subtitle-track`。
- [ ] **改字幕样式**：字幕样式面板改字号/颜色/位置后关闭，看 `settings-changed`
      是否被主壳持久化（下次启动保留）。
- [ ] **切服务器线路**：右键切线路，看 `route-changed` 紧接 `item-changed`、
      新 `PlaySessionId` 生效。
- [ ] **移动 / 缩放窗口**：拖窗口、改大小、最大化，看 `window-changed` 与下次启动的
      窗口几何还原。
- [ ] **坏 URL 制造 `playback-error`**：指向不可达地址，看诊断日志与 UI 原因文字，
      确认 `message` / `url` 已脱敏、无令牌泄漏。
- [ ] **自动连播**：第一集播完自动接第二集（骨架里的 `item-changed → file-loaded`），
      确认旧会话 Stopped、新会话 Started、进度连续。
- [ ] **采样 `time-pos` 行率**：用 `--watch` 观察一段，肉眼确认大约 100ms 一行、
      没有刷屏。
- [ ] **关闭无崩溃**：播放中直接关窗、播完自然退出，确认进程干净退出、无卡死、
      stdout 管道未写满导致的未响应。
- [ ] **进程命令行无凭据/无文件入口**：播放中查 `sealPlayer-player.exe` 的命令行
      （任务管理器 / Process Explorer / `wmic process get CommandLine`），确认**不含**
      `--playbackData` / `--deviceId`，也不含任何令牌。
- [ ] **无临时载荷文件**：确认 `%TEMP%/sealPlayer/` 下没有 `payload_*.bin` 残留
      （v4 起只经 stdin 匿名管道传明文帧，不再落盘）。
- [ ] **stdin 握手失败可见**：故意不喂帧（旧版主壳或直接双击 exe）启动，确认 stderr
      打印具体原因（如 `stdin closed before frame header`）且**退出码为 2**
      （见 `docs/troubleshooting.md §6`）。

### 临时倍速与失焦（审查 #6）

- [ ] 按住**鼠标右键** 400ms 以上 → 出现 2× 提示胶囊、播放确实加速；松开恢复原速，
      且不弹右键菜单。
- [ ] 短按右键（<350ms）→ 不加速、正常弹出右键菜单。
- [ ] 按住**右方向键** 400ms 以上 → 加速；松开恢复原速、**不**触发一次额外快进。
- [ ] 短按右方向键 → 只快进一次，不加速。
- [ ] **长按时切走窗口**（Alt+Tab / 最小化 / 点别的窗口）：保持按住键再切换，
      回到播放器后速度**已恢复原速**、提示胶囊消失；同样测鼠标右键。
- [ ] 两个输入交错：按住右键再按右方向键、先松方向键再松右键，确认没有卡在倍速、
      没有误快进、恢复的是手势开始前的原速（若原本是 1.5×，恢复后仍是 1.5×）。

### 倍速弹幕（审查 #7）

- [ ] 1× 播放：滚动弹幕从右到左完整走完、固定弹幕（顶/底）显示约 4 秒后淡出，
      不出现同轨两条重叠。
- [ ] 2× 播放：弹幕跟着画面一起快进，固定弹幕约 2 真实秒后**淡出结束才消失**
      （不是演到一半被硬切），滚动弹幕不挤在同一轨。
- [ ] 暂停时弹幕静止、恢复后位置连续；向前/向后 seek 后不残留旧弹幕、不重复铺满。
- [ ] 弹幕在屏期间**临时倍速**（长按右键）再松开，弹幕不跳帧、不提前消失。

### 纯文本与键盘可达（审查 #4 / #8）

- [ ] 构造含 `<img src="https://...">`、`<b>`、`&` 的弹幕 / 在线字幕标题 / 媒体名，
      确认**按字面显示**（尖括号可见）、没有触发额外网络请求（抓包或看诊断日志）。
- [ ] 封面/缩略图仍正常加载图片（纯文本化没有误伤 `Image`）。
- [ ] 播放列表面板：Tab 能进入结果列表 → ↑/↓ 移动、有 2px 紫色焦点框 →
      Enter/空格选中剧集并切换；鼠标点击后焦点与选中行一致。
- [ ] 在线字幕面板：同上，搜索结果可键盘选中下载；ASSRT 文件列表可用空格勾选，
      且**只切换一次**（不出现双触发导致选不中）。
- [ ] 原生模式（gpu-next + D3D11 叠层）下重复一遍焦点测试，确认 overlay 窗口
      激活后方向键不会被全局快捷键吞掉。

### 打包依赖与工具链（审查 #1 / #5）

- [ ] 构建机跑 `python tool/pe_audit.py dist --expect-qt <qt> --expect-openssl <ossl>`
      得 `PE_AUDIT_OK`；`dist/` 与 `dist/player/` 两处都有 3 个基础 CRT，
      `dist/player/` 有 `vulkan-1.dll`。
- [ ] **干净 Windows 真机点播**：按 `docs/clean_machine_acceptance.md` 逐项验收
      （本机已装 Vulkan 与 VC++ 运行库，做不了，必须由人在干净 VM / 第二台电脑执行）。
- [ ] 升级工具链后复核：原生模式视频渲染、无边框窗口、DirectWrite 字体（MiSans VF）、
      错误提示条、HTTPS 播放与在线字幕下载均正常。

冒烟全过、且确认当前实现就是标准答案后，才允许在改造前 `--record`；改造后一律
`--compare`。
