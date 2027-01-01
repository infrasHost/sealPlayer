# Seal Player 干净机发版验收清单

## 构建与上传

1. 更新 `pubspec.yaml` 的 `x.y.z+build`。安装器和便携 ZIP 文件名使用 `x.y.z`，GitHub tag 用 `vx.y.z`。商店 MSIX 使用 `x.y.z.0`，第四位由 Microsoft Store 保留。每次提交更新前，将前三位提高到 Partner Center 接受的下一版本。
2. 同时准备两个渠道时，运行 `powershell -NoProfile -ExecutionPolicy Bypass -File tool/build.ps1 -IncludeMsix`。依赖已就绪且单独执行测试时，可运行 `powershell -NoProfile -ExecutionPolicy Bypass -File tool/package.ps1 -IncludeMsix` 只构建打包。省略 `-IncludeMsix` 时生成桌面版。联合命令先输出桌面产物，再生成 MSIX；MSIX 打包报错时，已生成的桌面产物可独立验收。
3. GitHub Releases 上传 `build/dist/<版本>-candidate/` 中的安装器、便携 ZIP 和 `SHA256SUMS.txt`。发行说明附上对应源码和构建输入。[网络组件源码分发说明](network-source.md)
4. Partner Center 上传 `build/msix/<版本>.0/` 中的未签名 x64 MSIX。按同目录的 `SHA256SUMS.txt` 核对后提交审核，微软在商店发布时签名。[程序包版本规则](https://learn.microsoft.com/windows/apps/publish/publish-your-app/msix/app-package-requirements#package-version-numbering)

## 桌面版验收

分别使用未装 Flutter、Visual Studio、mpv、JVM、Vulkan SDK 的 Windows 10 x64（最低支持 1809 / 17763）和 Windows 11 x64；记录具体系统版本、显卡驱动与产物的 SHA-256。

1. **哈希核对**：对照 `SHA256SUMS.txt` 校验 `SealPlayer-<版本>-windows-x64-setup.exe` 与 `SealPlayer-<版本>-windows-x64.zip`。不要为了启动而预装任何运行库，缺 DLL 时记录原始文件名。
2. **安装向导**：分别验证“仅当前用户”与“所有用户”安装。检查中英文向导、开始菜单、可选桌面快捷方式、完成页启动与不开机自启。
3. **核心路径**：启动并确认「设置 → 关于」版本号、许可证可读；登录授权测试服，浏览海报、搜索并播放测试影片至少 30 秒，确认声画、暂停、拖动、字幕、全屏与返回。
4. **在线更新与托盘**：验证「设置 → 关于」检查更新流程；播放时关闭到托盘，确认声音停止且服务器不再显示正在播放；重复启动应唤起原实例；正常退出后确认无残留进程。
5. **卸载与数据保留**：默认卸载应保留 `%APPDATA%\infrasHost\Seal Player`，重装后设置仍在；使用测试数据验证“删除数据”分支，确认不影响旧版 `infrasHost\SealPlayer` 或其他账户数据。
6. **免安装版**：恢复干净快照，直接解压 zip 运行 `SealPlayer.exe`，重复启动、登录与播放检查。安装版与免安装版需分别记录结果。
7. **网络与日志**：在干净快照中先用应用首次连接有效证书的 HTTPS 测试服，分别验证直连和订阅线路可冷启动登录与播放。从托盘退出后，确认对应 mihomo 进程已退出。通过设置打开日志目录，确认能看到当前日志。

## 商店版验收

1. 用签名后的测试副本在测试机侧载，或从 Microsoft Store 安装已发布版本。验证首次设置、登录、直连、订阅线路、播放和退出清理。记录包版本、测试方式及系统 Build。
2. 在同一账户保留桌面版登录态和语言设置，首次打开商店版确认独立设置。分别打开日志，桌面版在 `%APPDATA%\infrasHost\Seal Player\logs`，商店版在 `%LOCALAPPDATA%\Packages\<包系列>\LocalCache\Roaming\infrasHost\Seal Player\logs`。
3. 两个渠道可同时运行，重复启动只唤醒同一渠道。安装版和便携版共用桌面数据及实例。检查商店版的商店更新入口、覆盖保留设置和卸载清理，以及桌面版的 GitHub 更新入口和数据保留。

记录格式：系统及内部版本 / 包名及 SHA-256 / 安装范围 / 成功项 / 失败步骤及报错 / 未测项（请勿附凭据）。
