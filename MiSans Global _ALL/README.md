# MiSans Global — 字体源文件放置目录

本目录只存放从小米官网下载的**压缩包原文件**。字体文件不入库，也不需要手动解压；构建脚本会在构建期自动抽取所需字体。除本 README 外，目录内所有内容都被 `.gitignore` 忽略。

## 1. 下载

- 下载页：<https://hyperos.mi.com/font/zh/download/>（点「一键下载全部」，共 13 个 zip）
- 许可协议 PDF：<https://hyperos.mi.com/font-download/MiSans字体知识产权许可协议.pdf>
- 许可问答：<https://hyperos.mi.com/font/zh/faq/>

## 2. 放置

把 13 个 zip **原样**放进本目录：不要解压、不要改名、不要删除。目录名 `MiSans Global _ALL` 含空格，请保持不变。

官方包的文件名并不统一，请勿「修正」，否则构建脚本会找不到成员：

- `MiSana Arabic.zip`（官方拼写如此，非 `MiSans`）
- `MiSans Thai .zip`（`Thai` 与 `.zip` 之间有一个空格）
- `MiSans Lao.zip` 归档内顶层目录带前导空格
- `MiSans TC.zip` 归档内的可变字体是 `Misans TC VF.ttf`（小写 `s`）

其余 10 个包（含 L3、Tibetan、Arabic、Devanagari、Gujarati、Gurmukhi、Khmer、Lao、Myanmar、Thai）本项目**不使用**，只是随官方「全部下载」一并放着。

## 3. 构建期自动抽取

`tool/prepare_fonts.py` 由 `tool/package.sh` 与 `tool/build_windows.ps1` 在构建前自动调用，只抽取 3 个可变字体：

| zip | 归档内精确路径 | 输出稳定名 | 内部 family | 字节数 |
| --- | --- | --- | --- | ---: |
| `MiSans.zip` | `MiSans/MiSans VF.ttf` | `MiSansVF.ttf` | `MiSans VF` | 20,000,736 |
| `MiSans Latin.zip` | `MiSans Latin/MiSans Latin VF.ttf` | `MiSansLatinVF.ttf` | `MiSans Latin VF` | 382,760 |
| `MiSans TC.zip` | `MiSans TC/Misans TC VF.ttf` | `MiSansTCVF.ttf` | `Misans TC VF` | 9,831,792 |

输出落到被忽略的 `app/assets/fonts/`（主壳 `pubspec.yaml` 引用）与 `player/build/Release/fonts/`（开发期直接运行播放器）；文件名去掉空格便于跨平台引用，**只改文件名，不修改字体任何字节、字形或 name table**，同时生成一份版权声明 `NOTICE.txt`。

缺少任一 zip、归档成员名不符或字节数不符时，构建**直接失败**并打印本页下载链接，不会静默回退到系统字体。

单独执行：`python tool/prepare_fonts.py`（脚本自行从 `tool/` 推导仓库根；也可用 `--root` 指定）。

## 4. 字体家族与字重轴

三个可变字体均为单轴 `fvar`：`wght` min **150** / default **330** / max **700**，含 10 个命名实例。默认实例 330 比常规 400 偏细，因此主壳与播放器都要显式处理字重映射。

静态字重文件的内部 family 是 `MiSans`（无 `VF` 后缀），与可变字体不同名，本项目**不使用**静态字重与 `woff` / `woff2`（Flutter 桌面不支持 Web 字体格式）。

## 5. 许可与版权

字体版权 © 小米科技有限责任公司（Xiaomi Inc.）所有，按《MiSans 字体知识产权许可协议》使用：免费商用、**允许作为嵌入式字体随应用分发**，前提是「在软件中特别注明使用了 MiSans 字体」；不得对字体或其组件进行改编或二次开发；不得单独再分发字体文件本身（该限制不适用于使用字体创作的应用等作品）。许可为可撤销授权。

本软件未改编字体文件，字体仅作为应用的一部分随发行包分发，不提供字体文件的独立下载。署名与官网协议链接见「设置 → 关于」及项目 README。

注意：**13 个官方 zip 内不含协议 PDF**，协议全文以上述官网链接为准。

## 6. 体积

13 个 zip 合计约 **381 MB**（仅本地源，不入库、不进发行包）。实际进入发行包的只有 3 个 VF 约 **30.2 MB**，主壳 `data/flutter_assets/` 与播放器 `player/fonts/` 各一份，合计约 **60 MB**。
