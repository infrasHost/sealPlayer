---
name: Seal Player
description: Windows 桌面播放器；用白色操作和局部磨砂承托影片，保持每个操作状态可辨。
colors:
  accent: "#FFFFFF"
  accent-muted: "#C9C9C9"
  background: "#202020"
  background-deep: "#171717"
  card: "#2D2D2D"
  text-primary: "#F2F4F8"
  text-secondary: "#B4B8C2"
  text-faint: "#989EAA"
  glass-tint: "#191D23A6"
  glass-border: "#FFFFFF40"
  glass-hover: "#FFFFFF20"
  glass-selected: "#FFFFFF30"
  settings-card: "#151A21"
  settings-hairline: "#30353D"
  rating-star: "#FFD54A"
  success: "#68C68B"
typography:
  display: {fontFamily: MiSans, fontSize: 40px, fontWeight: 600, lineHeight: 1.3}
  section-title: {fontFamily: MiSans, fontSize: 20px, fontWeight: 600, lineHeight: 1.4}
  settings-title: {fontFamily: MiSans, fontSize: 16px, fontWeight: 600}
  body: {fontFamily: MiSans, fontSize: 14px, fontWeight: 400}
  poster-title: {fontFamily: MiSans, fontSize: 15px, fontWeight: 500}
  badge-label: {fontFamily: MiSans, fontSize: 11px, fontWeight: 600}
rounded:
  sm: 4px
  md: 8px
  lg: 12px
  menu-row: 9px
  menu: 14px
spacing:
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 24px
  xxl: 32px
components:
  button-primary: {backgroundColor: "{colors.text-primary}", textColor: "{colors.background-deep}", padding: "10px 18px"}
  button-primary-hover: {backgroundColor: "{colors.accent}"}
  button-primary-pressed: {backgroundColor: "{colors.accent-muted}"}
  button-secondary: {backgroundColor: "{colors.glass-tint}", padding: "8px 16px"}
  search-field: {backgroundColor: "{colors.glass-tint}", height: 40px}
  library-tab: {height: 40px, padding: "0px 12px"}
  filter-chip: {backgroundColor: "{colors.glass-tint}", height: 40px}
  menu-row-selected: {backgroundColor: "{colors.glass-selected}", rounded: "{rounded.menu-row}", padding: "7px 13px"}
  poster-card: {rounded: "{rounded.md}", typography: "{typography.poster-title}"}
  poster-badge: {backgroundColor: "{colors.glass-tint}", textColor: "{colors.text-primary}", size: 24px, typography: "{typography.badge-label}"}
  settings-section: {backgroundColor: "{colors.settings-card}", rounded: "{rounded.lg}"}
---

# Design System: Seal Player

## Overview

**Creative North Star: "画面与控件相辅相成"**

一张亮色海报上，观众应该先认出影片，也能一眼看出播放入口。打开菜单后，不必移动鼠标试探，就能读出当前选项；改用键盘，同样能看见焦点。精致感来自这些细节，而不是让控件更淡、更小或更难找。

浏览时，封面和背景图提供色彩；操作使用白色与深色磨砂。设置页不必模仿海报墙：稳定的底色、对齐的名称和贴近选项的说明，更适合读参数。播放时只绘制需要的控件，不在影片上铺一层不透明页面。

**Key Characteristics:**
- 用影片的图像建立氛围，用白色标明操作。
- 能区分可操作、悬停、聚焦、已选和只读。
- 先读得清，再看得透；磨砂只占需要的区域。

## Colors

**操作白**（`accent`）用于焦点、进度和交互强调。主按钮静止时用略柔和的正文色填充，悬停才变纯白，按下转为中性灰。白色不是「已选」的唯一证据：菜单同时标记当前行，海报用勾号表示已看。

**窗口底**（`background`）承载工作区；**深背景**（`background-deep`）承接缺失图像或画面边缘。**磨砂底**（`glass-tint`）透出后面的内容；菜单行和筛选器在其上叠加不同透明度的悬停面与选中面。底部导航和库标签共用实心选中底 `#434955` 与细描边 `#54FFFFFF`，设置目录选中底为 `#343940`。**说明文字**（`text-secondary`）用于年份、参数和补充说明；较弱的文字仍要能读。成功和危险反馈保留语义色；警告与错误统一由 `InfoBar` 按严重程度着色，不另立 token。

首页轮播在年份前显示社区评分，详情页保留原有信息顺序。两处仅星形使用金黄色（`rating-star`），分数沿用该行文字颜色并保留一位小数。缺少评分时省略这一项及分隔符。

### 调色板之外的局部色

`tokens.dart` 里的颜色服务共享表面，页面自有的表面允许自带常量，不要求全部进调色板。改这些值前先看它们所在文件：

| 用在哪里 | 值 | 位置 |
| --- | --- | --- |
| 设置页与库墙底色 | `#0C1117` | `settings_page.dart`、`library_page.dart` |
| 开关关闭态、描边、旋钮 | `#333A43`、`#59616C`、`#C9CED6`、`#1A1F26` | `settings_widgets.dart` |
| 骨架底色与扫光 | `#30343A`、`#484D54` | `skeleton.dart` |

`surface`、`surfaceHigh`、`surfaceHover`、`divider`、`scrim`、`star` 六个 token 仍在 `tokens.dart` 中使用（占位图、菜单底色、播放器控件条、收藏星标），未列入本调色板。

**The Logo Rule.** 正式 Logo 保留原有蓝紫渐变；链接、焦点、进度和选中态不用 Logo 配色。海报、字幕和弹幕本身的色彩不受此限。

## Typography

中英文都用随应用分发的 MiSans（Regular、Medium、Semibold）。标题 Logo 缺失或加载失败时，原位显示大号片名。详情页始终在其下保留与宣传语同字号的小标题；首页则不在元数据中重复已显示的大号片名。

| 阅读任务 | 已用样式 |
| --- | --- |
| 从背景图上认出影片 | 详情文字标题沿用 Fluent `titleLarge`（40/52，600）；可换行，不以裁切片名换取固定高度。首页主图沿用同一字号，行高压到 1.15。 |
| 扫描内容区 | 横栏标题（20/28，600）；设置组标题（16，600），不和每一条设置争夺注意力。 |
| 选择海报 | 海报墙片名（15，500）最多两行；横栏片名（13，500）一行；年份（12）用次级文字。 |
| 读操作和参数 | 正文（14/20）；轨道参数（14，行高 1.43）；影片简介（15，行高 1.55）。 |
| 读数量 | 圆角标（11，600）；一至三位数保持同一字号。 |

## Layout

尺寸以 Flutter 逻辑像素计。常用间距为 4、8、12、16、24、32。浏览区标题与海报墙共用 24 的页边距；横栏标题上方留 32，下方留 12。不要让同一列的标题、海报和加载占位各自找一条对齐线。

- **首页与单库：** 首页「最新 · 库名 ›」的文字和箭头构成同一入口。单库七项导航与排序、筛选控件默认等高 40，大字号可增高。选中胶囊相对命中范围四边各内缩 4，随标签宽度变化，160 ms 滑向目标。筛选项同时占位，不先显示一项再把其余项挤进来。
- **详情：** 内容宽度达到 720 后，左边放影片身份和播放操作，右边放片源、轨道与简介；不足 720 则上下排列。选择器另看**右栏可用宽度**：默认字号下达到 730 才横排；文字放大时阈值同比提高。中窗因此可以保留双栏，而右边的选择器纵排。
- **轨道：** 先分版本，再分视频、音频、字幕。每类一排，可独立横向浏览。卡片同宽同高，宽度不超过 288；长参数在卡内查看，不撑高单张卡。只给当前版本的实际选择打标。
- **设置：** 一组用一块底，同行标签与控件对齐；子项比同级行再缩进 28。行的可用宽度低于 520、**或低于控件宽加 200** 时，普通控件移到名称下；开关仍靠名称右侧，说明仍跟随名称。

## Motion

页面动效共用 `SealMotion`（`lib/core/theme/tokens.dart`）。位移按逻辑像素计算，进入时先快后慢，返回时沿原路退场。窗口按钮固定，控件的实际位置决定拖窗排除区。

| 切换场景 | 动效 |
| --- | --- |
| 首页、媒体库、收藏、搜索 | 160 ms 内容淡换，背景与悬浮导航保持原位，选中胶囊滑向目标。搜索框保留输入焦点，退出搜索时结果跟随页面淡出。 |
| 媒体库下一级、直播、许可证 | 200 ms 从右侧 24 处移入，来源页向左退 8。返回用 180 ms。 |
| 媒体详情、设置 | 详情背景先接替，正文稍后从下方 16 处上浮，合计 220 ms。设置进入用 200 ms。浏览工具栏和底栏用 120 ms 淡出。 |
| 页内切换 | 单库标签按顺序左右移入 16，耗时 180 ms。进入单季和返回概览用 200 ms，恢复原位置。设置分类与网络标签只淡入内容区，耗时 140 ms。 |
| 播放器 | 直接进入。退出已加载的播放页时，320 ms 内将固定暗色雪花压成横线、收成冷白亮点，再露出上一页。保留正常播放结束上报。关闭面板、退出全屏、切集、加载中或播放失败时跳过。 |
| 滚动条 | 滚动或指针移到滚动条时显现。停滚并移开指针 600 ms 后，用 300 ms 淡出。拖动时保持可见。 |

开启系统减少动画时直接切换。切换账号立即清除旧账号的画面。后续共享元素沿用浏览路由的 Hero 控制器，配对标识须区分账号、媒体和入口。仅在目标首帧存在且图源一致时配对，其他情况保留普通转场。

## Elevation & Depth

**The Readable Glass Rule.** 先读得清，再看得透。在明亮海报上检查文字、行选中面和键盘焦点，三者都清楚后再判断背景是否透出。

浏览控件在自己的轮廓内裁切背景模糊（`WindowGlass`，双轴 sigma 12），再加磨砂底和一圈浅描边。菜单的边界靠裁切、描边和行底色成立，不需要给每个条目加阴影。设置分组则用稳定实底和细分隔线。首页清晰主图与铺满窗口的模糊背景是两层；不要把主体一起模糊。

**播放器例外：** 视频由独立 HWND 绘制，Flutter 模糊采不到视频。画面上的菜单只画局部半透明底；不要用全窗底色或网页式背景模糊模拟视频叠层。

## Shapes

胶囊表示可点击的命令或切换入口；菜单和内容容器用圆角矩形，保留可对齐的直边。菜单外壳圆角 14、行圆角 9；海报角 8，设置组角 12。海报角标是直径 24 的**正圆**，不是随数字变宽的胶囊。

胶囊与少数容器用自己的半径，不在 4/8/12 的标度内：

| 用在哪里 | 半径 | 位置 |
| --- | --- | --- |
| 顶栏圆形按钮、选服器、搜索框、底部导航、库标签、筛选器、详情图标按钮 | 28（`WindowGlass` 默认） | `window_chrome.dart` |
| 搜索框焦点内框、原生窗口按钮 | 24 | `app_shell.dart`、`window_chrome.dart` |
| 底部导航、库标签与设置目录选中行 | 22 | `window_chrome.dart`、`settings_page.dart` |
| 选服器弹层 | 18 | `server_picker.dart` |
| 轨道卡 | 16 | `detail_playback.dart` |
| 类型与标签网格 | 10 | `facet_grid.dart` |

## Components

| 组件 | 如何判断做对了 |
| --- | --- |
| 主按钮 / 次按钮 | 主操作白底深字；次操作用磨砂底和描边。次按钮的悬停、按下反馈覆盖整个命中面。不可用不等于隐藏，也不因视觉统一而改变启用条件。 |
| 下拉与菜单 | 展开时保持原页面清晰，磨砂仅限菜单内。文字选择框按触发器实际宽度展开，图标命令菜单按内容定宽。下拉箭头在 160 ms 内随开合旋转半圈，排序方向图标保持原意。选项至少高 40，左右各留 7，悬停、选中与点击区域占满整行。支持上下键，选中有标记，焦点另有白边。只读选择器显示实际值，无值才显示 `—`。 |
| 选服器 | 面板宽度上限 352，留白 12。卡片优先显示名称，同名时补充账号，下方为备注和可选的观看日期。手动排序支持拖拽与键盘移动。 |
| 搜索与导航 | 搜索框和范围切换同在一个胶囊内，仍是两个操作目标。顶栏空白可以拖窗；输入框、导航和原生窗口按钮不能被拖动命中区吞掉。 |
| 筛选 | 无生效条件时显示斜线漏斗，有条件时显示普通漏斗。它表达筛选状态，不表示按钮不可点；展开面板不等于条件已生效。 |
| 海报与角标 | 右上角先判已看，再判未看数量；超过 999 仍显示 `999`。部分观看进度沿封面底边绘制。类型与标签封面直接使用 Emby 返回的单张图，客户端不拼四宫格。 |
| 设置组 | 同级行之间有细线，说明与所属行之间没有分隔线。把操作放进同组，不为每个开关再包一张卡。 |
| 加载占位 | 一组骨架按最终排版占位，共用一次从左向右的扫光与呼吸（1500 ms）。减少动态效果时保留静态形状；已有当前账号缓存时先显示内容。登录、备份和播放缓冲是操作进度，不伪装成内容骨架。 |

实现依据：[设计值](lib/core/theme/tokens.dart)、[按钮主题](lib/core/theme/theme.dart)、[窗口磨砂与命中区](lib/core/router/window_chrome.dart)、[菜单](lib/core/widgets/glass_menu.dart)、[海报与角标](lib/core/widgets/media.dart)、[骨架](lib/core/widgets/skeleton.dart)、[详情分区](lib/features/detail/detail_summary.dart)、[轨道](lib/features/detail/detail_playback.dart)、[设置组](lib/features/settings/settings_widgets.dart)。组件预览是对这些 Flutter 控件的 HTML/CSS 转译，不是另一套运行时主题。

## Do's and Don'ts

### Do
- 在明亮和深色海报上各检查一次菜单，再只用键盘检查焦点和当前选项。
- 在中窗和放大文字时检查详情：右栏可先改纵排，不必过早拆掉左右分区。
- 保留单版本、单音轨的真实值；无选项可换时，保留可读性并禁用操作。

### Don't
- 不把 Logo 蓝紫色带回链接、进度、焦点或普通按钮。
- 不把只读、已选和悬停做成同一种灰，也不用颜色代替全部状态提示。
- 不用全窗不透明层遮住视频，不用骨架替换已有的当前账号内容。
