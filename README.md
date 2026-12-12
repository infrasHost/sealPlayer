# Seal Player

Seal Player 是面向 Windows x64 的 Emby 客户端，使用 Flutter 和 libmpv 播放。目标系统为 Windows 10 1809（17763）及以上或 Windows 11。使用前需准备自己的 Emby 服务器地址和账户。

## 安装和使用

- **安装版**：运行 `SealPlayer-2.3.2-windows-x64-setup.exe`，选择为当前用户或所有用户安装。桌面快捷方式可选，不会设置开机自启动。
- **免安装版**：将 `SealPlayer-2.3.2-windows-x64.zip` 完整解压到新目录，再运行 `SealPlayer.exe`；不要只复制 exe。程序不需要单独安装 mpv。
- **校验下载**：在 PowerShell 中执行 `Get-FileHash -Algorithm SHA256 <文件路径>`，与同批次 `SHA256SUMS.txt` 比较。此版本未签名；哈希不能证明下载来源可信。
- 首次启动或从 2.1.1 升级时，先确认网络出口，再登录或打开媒体库。直连也经本实例 mihomo；不接管系统代理。订阅管理和可选的本地 MetaCubeXD 面板在「设置 → 网络」。硬件解码、音频输出和字幕受显卡驱动、外设及媒体格式影响。
- 两种发行方式使用同一份 `%APPDATA%\infrasHost\Seal Player` 数据。免安装不代表凭据随 U 盘迁移。卸载默认保留数据；旧版无空格的 `SealPlayer` 目录不是本版数据目录。
- 海报缓存位于 `%TEMP%\SealPlayerImages`，日志位于应用数据的 `logs` 子目录。提交问题前检查并遮盖服务器地址、令牌和个人信息；不要上传备份或凭据文件。

## 2.3.2 更新

- 优化首页 Hero 与详情、媒体库布局，修复窄窗口和大字号下的内容显示；减少不必要的背景遮罩，提升文字可读性。
- 改进剧集浏览、选集和播放器菜单交互；修复播放重试、切集及快速重播时的会话状态问题。
- 限制缓存淘汰范围并减小剧集请求数据；增强备份恢复失败时的回滚保护。

## 2.3.1 更新

- 媒体库新增库内七个分页，支持排序与同行筛选。首页「最新」标题可直接进入对应媒体库；加载中的内容按实际布局显示骨架。
- 详情页采用独立顶栏，按窗口宽度排布播放区和片源选择区。各版本的视频、音频和字幕分行展示，可横向浏览等大的轨道卡片。
- 统一设置、下拉菜单、按钮、海报计数和已看标记的材质与配色；修正顶栏可拖动范围，不遮挡按钮和搜索框。

## 2.3.0 更新

- 首页、媒体库、设置和播放器采用统一的深色界面。搜索默认只查当前服务器，可切换为搜索全部服务器。
- 左上角选服器可添加账号；各行的「…」分别提供账号编辑、线路和本机移除。跨服浏览和播放不改变默认账号。
- 窗口播放器支持独立置顶；最大化保留 Windows 任务栏，全屏播放铺满显示器。离开播放器后自动解除置顶。

## 从源码构建

使用 Windows x64、Flutter 3.44.4、Visual Studio 2022（桌面 C++ 工作负载、Windows SDK 及 x64 VC++ Redist）、Inno Setup 6.7.3 和 Python 3.11 及以上版本。首次构建需准备固定版本的 mihomo、MetaCubeXD、libmpv、MiSans 和 Vulkan Loader；脚本按 SHA-256 校验依赖。网络组件的版本及源码输入见 `tool/mihomo-phase1.lock.json`。不要用来源不明的系统 DLL 替换随包依赖。

Trakt 登录需要为 Seal Player 注册一个 Trakt 应用，回调地址填 `http://127.0.0.1:45873/callback`，并把公开的 Client ID 通过环境变量 `TRAKT_CLIENT_ID` 交给构建脚本；`flutter run` 时改用 `--dart-define=TRAKT_CLIENT_ID=...`。没有 Client ID 时应用照常构建，只是 Trakt 登录不可用。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/build.ps1
```

脚本分析代码、运行测试，在临时目录重新构建 Windows Release，生成安装器、便携 ZIP、独立网络组件源码包和 `SHA256SUMS.txt`，输出到 `build/dist/2.3.2-candidate/`。加 `-SkipBuild` 可只准备依赖、分析和测试。只有面向 `main` 的 PR 会在 GitHub 的 Windows 环境运行这套检查；同一 PR 更新时取消旧任务。GitHub Release 的下载附件来自发布时上传的正式包，不由 PR 检查创建。

## 许可证与验收

应用许可证见 `LICENSE`。字体、播放器、编解码库和其他组件各自的许可见 `licenses/` 和应用内许可证。项目地址：<https://github.com/infrasHost/sealPlayer>。公开分发前需核对该版本及所附 GPL 组件的完整对应源码可获取，满足第三方许可条件。

源码工程中的 `docs/release-checklist.md` 记录干净机验收步骤；`docs/smoke.md` 是历史开发测试，不替代本版验收。

界面设计规范见 `DESIGN.md`，设计值与组件预览见 `.impeccable/design.json`。
