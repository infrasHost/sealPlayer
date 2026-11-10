# 干净 Windows 真机验收清单（缺 DLL / `0xC0000135`）

> 这份清单是给「一台什么运行库都没装的新电脑」用的，用来确认「干净机上  
> 播放器起不来」真的修好了。**构建机做不了这个验收**：本机已经装了  
> Vulkan 运行库、VC++ 2015-2022 Redistributable、Qt 和 Python，缺 DLL 的  
> 毛病会被系统里已有的 DLL 掩盖，所以只能由用户另找一台干净机来跑。

## 为什么要单独验

- `dist/player/libmpv-2.dll` 的 PE **普通导入表**里硬写了 `vulkan-1.dll`，  
  一加载这个 DLL 就会去找它（延迟导入目录是空的，跟 `vo=gpu-next`、  
  `gpu-context=d3d11` 怎么设都没关系）。干净机没装 Vulkan 运行库 →  
  直接 `0xC0000135`。
- `dist/sealplayer.exe`（主壳）和 `dist/player/sealPlayer-player.exe`  
  （播放器子进程）都是 MSVC 编的，动态链 `MSVCP140.dll` /  
  `VCRUNTIME140.dll` / `VCRUNTIME140_1.dll`。干净机没装 VC++ 运行库 →  
  同样起不来。
- **最易漏的一点**：两个 exe 各自以**自己所在目录**为 DLL 搜索起点，  
  `dist/player/` 不会回退到 `dist/`。所以 `dist/` 根目录和  
  `dist/player/` 必须**各自**放好那三个基础 CRT，光放一边等于没修。

## 准备

- [ ] 一台 Win10 / Win11 64 位，虚拟机或第二台电脑都行。
- [ ] 确认它**没有**装：Qt、Visual Studio / `vc_redist.x64.exe`  
  （VC++ 2015-2022 Redistributable）、Vulkan SDK / Vulkan Runtime、  
  Python。在「设置 → 应用」里搜 `Microsoft Visual C++` 和 `Vulkan`  
  核对一遍。
- [ ] 构建机上先跑静态审计（不需要干净机）：  
  `python tool/pe_audit.py dist --expect-qt 6.11 --expect-openssl 3.5`  
  必须打印 `PE_AUDIT_OK`；再手工确认 `dist/` 与 `dist/player/` 两边  
  都能看到 `MSVCP140.dll`、`VCRUNTIME140.dll`、`VCRUNTIME140_1.dll`，  
  且 `dist/player/` 里还能看到 `vulkan-1.dll`。
- [ ] 把**整个** `dist/` 原样拷到干净机（U 盘 / 共享目录都行），目录内容  
  不要拆、不要只拷 exe。

## 验收步骤（按顺序，每步记结果）

### 第 1 步：不装任何运行库，直接双击

- [ ] 在干净机上**什么都别装**，直接双击 `dist/sealplayer.exe`。
- [ ] 期望：主壳窗口正常出现，能登录 / 浏览媒体库。
- [ ] 若弹窗报错，记下**原文**和退出码，对照下表：

| 现象                                           | 典型弹窗文案                                      | 大概率原因                                                                                         |
| -------------------------------------------- | ------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `0xC0000135` / `STATUS_DLL_NOT_FOUND`        | 「无法启动此程序，因为计算机中丢失 XXX.dll。尝试重新安装该程序以解决此问题。」 | 缺 `vulkan-1.dll` 或某个 VC CRT DLL                                                               |
| `0xC0000139` / `STATUS_ENTRYPOINT_NOT_FOUND` | 「无法定位程序输入点 … 于动态链接库 … 上。」                   | DLL 在、但版本不对；先核对是否从系统目录抢先加载了其它版本的 CRT（随包 CRT 已统一为 14.42.34433.0，见 `tool/runtime/LICENSES.txt`） |
| `0xC0000142` / `STATUS_DLL_INIT_FAILED`      | 「应用程序无法正常启动(0xc0000142)。请单击“确定”关闭应用程序。」     | DLL 初始化失败，常伴随上面两种                                                                             |

定位方法：

1. **事件查看器** → Windows 日志 → 应用程序，找出错时间附近的  
   「应用程序错误」/「SideBySide」事件，里面常直接写出缺哪个 DLL。
2. **Dependencies**（开源工具，Dependency Walker 的替代品）打开报错的  
   exe，会把找不到的 DLL 标红。**分别**打开 `dist/sealplayer.exe` 和  
   `dist/player/sealPlayer-player.exe`，因为两边搜索起点不同。
3. 干净机没 Python 跑不了 `pe_audit.py` 时，把同一份 `dist/` 拿回构建机  
   跑 `python tool/pe_audit.py dist --expect-qt 6.11 --expect-openssl 3.5`，  
   它会一次列出所有 `MISSING_RUNTIME_DLL`。

### 第 2 步：点播，确认子进程也起得来（最容易漏）

- [ ] 主壳里点开任意一部片，确认 `dist/player/sealPlayer-player.exe`  
  **进程真的起来了**（任务管理器看得到），播放器窗口出现、不是秒退。
- [ ] 这一步专门验 `dist/player/` 侧：**主壳能开 ≠ 子进程能开**。两个 exe  
  用各自目录的 CRT，漏放 `dist/player/` 的 CRT 或 `vulkan-1.dll`  
  会到这一步才暴露。
- [ ] 若主壳能开、点播却提示「没能载入内容」，先分清是缺 DLL（本文件  
  第 1 步、`0xC0000135`）还是启动帧问题（`docs/troubleshooting.md
      §6 stdin 握手`）。

### 第 3 步：画面与交互

- [ ] 视频画面正常出图（不是黑屏 / 一直「正在加载」）。
- [ ] 字幕、弹幕、控制栏都看得见、能操作。
- [ ] 暂停 / 继续、拖动进度、倍速各试一下。

### 第 4 步：冷启动 3 次

- [ ] 完全退出主壳和播放器进程后冷启动 3 次，每次都能进主界面并点播出  
  画面（排除「第一次靠残留状态蒙混过关」）。

### 第 5 步：顺手确认 S1 的 stdin 协议没有回退

- [ ] `%TEMP%/sealPlayer/` 下**没有** `payload_*.bin` 之类落盘文件。
- [ ] 用 Process Explorer（或任务管理器「详细信息」→ 属性看命令行）确认  
  `sealPlayer-player.exe` 的命令行**没有**令牌、没有  
  `--playbackData` / `--deviceId` 参数。

### 第 6 步：回填结果

- [ ] 把下面这张表填好，贴回本轮交付说明 / 本文档。

| 项                                             | 记录             |
| --------------------------------------------- | -------------- |
| Windows 版本 + 内部版本号（`winver`）                  |                |
| 已装补丁（`systeminfo` 或「Windows 更新 → 更新历史记录」）     |                |
| 是否确认未装 Qt / VC++ redist / Vulkan SDK / Python |                |
| `pe_audit.py` 输出（粘贴 `PE_AUDIT_OK` 那几行）        |                |
| 第 1 步：双击 `sealplayer.exe`                     | 通过 / 失败（附弹窗原文） |
| 第 2 步：点播、`sealPlayer-player.exe` 是否起来         | 通过 / 失败        |
| 第 3 步：画面 / 字幕 / 弹幕 / 控制栏                      | 通过 / 失败        |
| 第 4 步：冷启动 3 次                                 | 通过 / 失败        |
| 第 5 步：无 `payload_*.bin`、命令行无令牌                | 通过 / 失败        |
| 备注 / 异常                                       |                |

> 只要第 1、2 步出现 `0xC0000135` / `0xC0000139` / `0xC0000142`，**先别**  
> 装运行库把问题盖过去——把弹窗原文和事件查看器内容记下来，那正是这份  
> 清单要抓的证据。官方 `vc_redist.x64.exe` 只能作为兜底；便携目录的正确  
> 修法是把 DLL 放在 exe 同目录（app-local），见  
> `docs/troubleshooting.md §7`。
