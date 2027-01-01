<div align="center">
  <img src="assets/logo.svg" width="72" height="72" alt="Seal Player Logo" />
  <h1>Seal Player</h1>
  <p><strong>面向 Windows 的多服务器 Emby 播放器，装好就能看。</strong></p>
  <p>多服务器 / 多线路 · 内置代理 · 一起看 · 求片 · 离线下载<br />libmpv 播放 · HDR 与杜比视界 · 字幕与弹幕 · 观影记录同步</p>

  <p>
    <img src="https://img.shields.io/badge/Platform-Windows%20x64-475569" height="20" alt="Windows x64" />
    <img src="https://img.shields.io/badge/Core-Flutter%20%2B%20libmpv-0f172a" height="20" alt="Flutter + libmpv" />
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-16a34a" height="20" alt="GPL-3.0 License" /></a>
  </p>

  <p><strong><a href="https://github.com/infrasHost/sealPlayer/releases">下载</a></strong> | <strong><a href="https://github.com/infrasHost/sealPlayer/releases">更新日志</a></strong> | <strong><a href="https://github.com/infrasHost/sealPlayer/issues">问题反馈</a></strong></p>

  <p>
    <a href="#主要功能">主要功能</a> |
    <a href="#安装与更新">安装与更新</a> |
    <a href="#更新日志">更新日志</a> |
    <a href="#从源码构建">从源码构建</a> |
    <a href="#协议与链接">协议与链接</a>
  </p>
</div>

<p align="center">
  <img src="docs/images/hero-main.jpg" alt="Seal Player 主界面" width="100%" />
</p>

---

## 主要功能

- **多服务器与线路**：同时登录多台 Emby 服务器，每台可配多条线路，支持测速、排序、备注和私密隐藏；跨服浏览不改变默认账号。
- **内置代理**：在应用内管理订阅、节点、策略组和规则（内置 mihomo），可按服务器或服务选择直连、内置代理或跟随系统代理。
- **播放**：基于 libmpv，支持 HDR 与杜比视界、硬件解码、画面缩放、片头片尾跳过、连播和进度条缩略图。
- **字幕与弹幕**：支持内封与外挂字幕、在线搜索字幕、样式实时预览；弹幕支持多个来源、简繁转换和屏蔽规则。
- **一起看**：用房间码或邀请链接和朋友同步观看同一台服务器上的影片，房主可审核入房、锁定房间。
- **求片**：内置 Seerr，在「探索」里浏览和提交求片。
- **离线下载**：下载影片或跨季多集到本地，断网也能续播，重新联网后同步进度。
- **观影记录**：按账号记录播放进度和已看标记，可从 Emby 合并，并同步到 Trakt、Simkl。

---

## 安装与更新

从 [Releases](https://github.com/infrasHost/sealPlayer/releases) 下载，需要 Windows 10 1809 及以上或 Windows 11（x64）。使用时准备自己的 Emby 服务器地址和账户。

- **安装版**：运行 `SealPlayer-<版本>-windows-x64-setup.exe`，可选为当前用户或所有用户安装，不会设置开机自启动；已安装时直接升级。
- **免安装版**：把 `SealPlayer-<版本>-windows-x64.zip` 完整解压到新目录，再运行 `SealPlayer.exe`，无需单独安装 mpv。
- **在线更新**：可在应用内「设置 → 关于」检查并下载新版本；安装版会自动拉起安装程序完成升级，免安装版会在退出后由内置更新程序完成原地替换。
- **校验**：安装器和程序未做代码签名。下载后可在 PowerShell 运行 `Get-FileHash -Algorithm SHA256 <文件路径>`，与同批次的 `SHA256SUMS.txt` 核对。
- **数据**：两种版本共用 `%APPDATA%\infrasHost\Seal Player`，卸载默认保留数据。Emby 密码用 Windows DPAPI 在本机加密保存，备份不含密码。
- **首次使用**：先在「设置 → 网络」确认网络出口，再登录或打开媒体库。直连也经本实例内置代理，不接管系统代理。

---

## 更新日志

每个版本的更新内容随发行一起发布在 GitHub Releases：

**<https://github.com/infrasHost/sealPlayer/releases>**

---

## 从源码构建

使用 Windows x64、Flutter 3.50.4（Dart 3.14.4）、Visual Studio 2022（桌面 C++ 工作负载、Windows SDK 及 x64 VC++ Redist）和 Inno Setup 7（兼容 6.7.3）。首次构建需准备固定版本的 mihomo、MetaCubeX 地理数据、libmpv、MiSans 和 Vulkan Loader，脚本按 SHA-256 校验依赖；网络组件的版本及校验值见 `tool/mihomo-phase1.lock.json`。不要用来源不明的系统 DLL 替换随包依赖。

观影记录同步使用公开桌面应用的 Client ID。构建脚本读取下表中的环境变量，GitHub Actions 读取同名仓库变量；本地运行可用 `--dart-define=SIMKL_CLIENT_ID=...` 等参数覆盖。浏览器登录需注册对应回调地址。

| 服务 | 构建变量 | 回调地址 | 默认状态 |
| --- | --- | --- | --- |
| Trakt | `TRAKT_CLIENT_ID` | `http://127.0.0.1:45873/callback` | 配置后可登录 |
| Simkl | `SIMKL_CLIENT_ID` | `http://127.0.0.1:45874/callback` | 内置公开 ID，授权范围为 `media:read media:write` |
| WeTrakr | `WETRAKR_CLIENT_ID` | `http://127.0.0.1:45875/callback` | 未配置时卡片置灰，注入后启用 |

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/build.ps1
```

脚本准备依赖、分析代码、运行测试，再构建安装器、便携 ZIP 和 `SHA256SUMS.txt`，输出到 `build/dist/<版本>-candidate/`。加 `-SkipBuild` 可只准备依赖、分析和测试。

同时准备 Microsoft Store 发行时，加 `-IncludeMsix`。从同一次 Release 构建额外生成 x64 MSIX 和单独的校验文件，输出到 `build/msix/<版本>.0/`。联合打包需要支持 `desktop7:Shortcut` 的 Windows SDK（如 10.0.22621）。发版、上传和干净机验收步骤见[发版清单](docs/release-checklist.md)。

---

## 协议与链接

- **开源协议**：[GPL-3.0](LICENSE)，附加署名条款见 [NOTICE](NOTICE)。公开分发前需核对该版本及所附 GPL 组件的完整对应源码可获取。
- **第三方组件**：字体、播放器、编解码库和网络组件各自的许可见 [licenses/](licenses) 和应用内「许可证」。
- **内置网络组件**：mihomo 与 MetaCubeX 地理数据的来源和校验说明见 [docs/network-source.md](docs/network-source.md)。
- **界面设计规范**：[DESIGN.md](DESIGN.md)
- **问题反馈**：[GitHub Issues](https://github.com/infrasHost/sealPlayer/issues)。提交前请检查并遮盖服务器地址、令牌和个人信息，不要上传备份或凭据文件。

---

## 免责声明

- **只是一个播放器。** Seal Player 不提供、不托管、不内置任何影视或其他受版权保护的内容，也不提供任何片源、下载链接或内容索引。软件本身不包含任何版权内容。使用者需要自行准备合法的媒体服务器与内容，并自行确认其来源和使用方式符合所在地区的法律法规；因使用本软件观看、下载或获取内容而产生的版权或其他法律纠纷，由使用者自行承担，与本项目及其贡献者无关。
- **代理只有功能，没有服务。** 软件内置的网络代理仅是客户端工具，用来连接使用者自己配置的订阅和节点。本项目不提供、不销售、不代为搭建任何代理服务、节点或订阅，也不保证任何线路的可用性与稳定性。使用者需自行准备相关服务，并遵守所在地区的法律法规。
- **AI 高度辅助开发。** 本项目的代码与文档在开发过程中大量使用 AI 辅助生成，未经逐项人工验证，可能存在尚未发现的功能缺陷、安全风险或错误。请自行评估使用风险，重要数据先备份；因软件缺陷造成的数据丢失、播放异常或其他损失，本项目及其贡献者不承担责任。

本软件按「现状」提供，不附带任何明示或暗示的担保。发现问题欢迎通过 [GitHub Issues](https://github.com/infrasHost/sealPlayer/issues) 反馈。
