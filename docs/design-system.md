# THUdo 设计系统与动效加载规范

> 关联文档：[全量页面与布局清册](./pages-and-subpages-inventory.md) · [卡片与桌面小组件清册](./cards-and-widgets-inventory.md)  
> 代码目录：`lib/core/design_system/`、`lib/core/widgets/`、`lib/core/swr_resource.dart`

设计原则：**信息密度不降、扫描路径更短、数字排版对齐（Tabular Figures）、状态语义统一、弱网/离线/报错隔离不退化、无障碍减弱动效全覆盖**。

## 1. 核心 Design Tokens

| Token 维度 | 规范定义 | 适用范围 |
| :--- | :--- | :--- |
| **语义色阶（Semantic Tone）** | `brand`（清华紫主色）、`success`（翡翠绿：空闲/在线/正常）、`warning`（琥珀黄：临期/偏低/部分忙碌）、`danger`（绯红：逾期/退回/低额预警 `<¥20` 或 `<¥10`/考试当日）、`info`（钴蓝：未读/进行中）、`neutral`（石板灰：缓存/次要元数据） | 全量 `ThudoStatusPill`、左竖条、进度环、小组件主题 |
| **深色模式色阶** | Dark Editorial Utility 低眩光深色表面层次（`surfaceBase` / `surfaceElevated` / `surfaceSunken`），保持卡片边界清晰与高信息可读性 | 全应用深色主题 |
| **数字排版（Numeric Type）** | 金额（`¥XX.XX`）、倒计时、GPA、学分、余量比（`A / B`）、周次、时间段统一启用 `FontFeature.tabularFigures()`，避免刷新抖动 | Hero 倒计时、16 张 Glance、财务/教务/体育 KPI、原生小组件 |
| **表面层级（Elevation L0–L3）** | **L0** 焦点/实时 Bento 主卡（`radius 16`）；**L1** 标准业务卡（`radius 14`，`ThudoSurface` 默认态）；**L2** 增强入口卡（`radius 12`，淡底色强调）；**L3** Ghost Card 轻目录卡（`radius 10`，1px 发丝边框 + 极淡底） | 首页概览、服务大厅 L0–L3 分层、二级详情页 |
| **满行等宽布局原语** | `ThudoEqualRow`（同行胶囊/按钮均分满行）、`ThudoFilterPill(expand: true)`、`ThudoDialog.actions` 满行等宽、`ThudoTabs(scrollable: false)`、统一 `ThudoPageScaffold` 内容宽度上限 | 全站筛选条、操作栏、弹窗按钮与 Tab 栏 |

## 2. 共享视觉与可视化原语

定义于 `lib/core/widgets/thudo_visual_primitives.dart` 与 `lib/core/widgets/thudo_forui_primitives.dart`：

| 原语名称 | 职责与核心形态 | 典型使用场景 |
| :--- | :--- | :--- |
| **`ThudoStatusPill`** | 统一状态胶囊：`tone`（6 语义色）、`size`（`xs`/`sm`）、可选前置 `icon` 或 `ThudoPulseDot`、可选 `onTap` | 新鲜度徽章、紧急度/逾期、低额预警、考试/重要/网页版/原生标签 |
| **`ThudoArcGauge`** | 220° 半圆弧形仪表盘（内置 `TweenAnimationBuilder` 弧度入场动画） | 教务 GPA 仪表盘、Glance 教务微缩版、体育信用分 |
| **`ThudoProgressRing`** | 圆形进度环（内置入场扫动动画） | 学期进度、图书馆馆情空座率、体育信用分环、体测总分 |
| **`ThudoSegmentedBar`** | 多段水平比例条（内置宽度平滑补间） | 洗衣机状态分布、成绩分档、培养方案学分、财务占比、三源待办占比 |
| **`ThudoTearOffDateBadge`** | 拟物撕页日历徽标（语义色顶栏 + 粗体 Tabular 日期 + 可选倒计时角标） | 教务考试卡、校内活动日程、信息门户倒计时、首页考试高亮 |
| **`ThudoMiniSparkline`** | 轻量折线趋势图（内置左→右描绘入场动画；不足 2 点自动退化为基准横线） | 校园卡近 7 笔余额走势、宿舍电费日耗趋势 |
| **`ThudoDotMatrix`** | 紧凑 4 态状态点阵（`AnimatedContainer` 平滑切换） | 课表密度、在修课程、空闲教室余量、网络自助在线终端 |
| **`ThudoPulseDot`** | 实时脉冲状态点（内置 `RepaintBoundary` 与自动停帧） | **仅用于真正实时进行中状态**（正在上课/直播/在线/正在同步）；静态未读/待办一律设 `animate: false` |
| **`ThudoEmptyStateCard`** | 标准化空态卡（图标底座 + 标题 + 说明 + 可选 CTA） | 无课、无待办、未绑定宿舍楼等 |
| **`ThudoErrorStateCard`** | 标准化异常/离线/重登卡（语义左竖条 + 明确原因 + 缓存标注 + 重试/重登） | 首页/工作台/弹窗局部报错隔离 |
| **`ThudoSurface.leadingAccentColor`** | 容器内部统一裁切圆角绘制左侧语义色条（默认 `3.5px`） | 课表、待办、公告、财务、THOS 列表项 |
| **`GlanceVisualSpec`** | 强类型微可视化声明模型（`sealed class`） | 驱动 16 张服务 Glance 卡片按数据语义渲染专属微图 |

## 3. 动效与过渡规范 (`lib/core/design_system/thudo_motion.dart`)

### 3.1 统一 Motion Tokens
- **时长阶梯**：`instant (0ms)` / `fast (140ms)` / `normal (220ms)` / `medium (280ms)` / `slow (460ms)` / `shimmer (1350ms)`。
- **标准曲线**：`standard (easeOutCubic)`、`emphasized (easeInOutCubicEmphasized)`、`decelerate (easeOutQuart)`、`spring`。
- **无障碍与测试安全**：
  - 所有显式/隐式动画时长均经由 `ThudoMotion.durationOf(context, d)` 计算，系统开启减弱动效（`MediaQuery.disableAnimationsOf`）时自动降为 `Duration.zero`。
  - 所有无限循环动画（扫光、呼吸灯）均经由 `ThudoMotion.shouldAnimateLoop(context)` 门控，在减弱动效、`TestWidgetsFlutterBinding` 或 `TickerMode.of(context) == false` 时自动停帧，避免 `pumpAndSettle` 超时与后台耗电。

### 3.2 通用过渡与交互原语
- **`ThudoAnimatedSwitcher`**：跨根本态（冷启动 `loading` / `empty` / `error` / `ready`、列表 ↔ 详情、根级认证状态机）淡入淡出 + 轻微位移过渡。**严禁**将 `isRefreshing`、`isFromCache`、`fetchedAt` 等刷新或来源状态编入子组件 `Key`，确保缓存→实时就地更新零闪烁、零淡出重建。
- **`ThudoAnimatedReveal` / `ThudoCollapsibleSection` / `ThudoExpandChevron`**：条件横幅、错误提示与折叠面板平滑展开/收起，配合箭头 180° 旋转。
- **`ThudoFixedProgressSlot`**：固定高度顶部细进度槽，后台静默刷新显隐时**零垂直布局跳动（CLS = 0）**，是同上下文 SWR 后台刷新的首选非侵入式进度指示。
- **`ThudoStaleOverlay`**：默认 `staleOpacity: 0.86`、`blockInteraction: false`，**仅限用户显式切换不同实体/周期**（如切换学年学期、切换楼栋或切换目标日期）且新目标尚未返回时，轻度区分「当前为旧目标数据」。**严禁**用于同上下文的 SWR 启动刷新、下拉刷新或手动刷新，避免压暗或遮盖已立即可见的缓存内容。
- **`thudoImageFrameBuilder`**：配合 `gaplessPlayback: true` 实现图片解码完成后的柔和淡入（校历高清图、公告插图、海报、证件照）。
- **弹窗与按钮**：`showThudoDialog` 自动透传 `showFDialog` 进出场缩放淡入动画；`ThudoButton` / `ThudoButton.icon` 原生支持 `loading` 与 `loadingLabel` 独立转圈；`ThudoTappable` 统一 Hover/Press 反馈与轻按微缩（`0.988`）。
- **路由转场（`thudo_theme.dart`）**：Android 采用 `FadeForwardsPageTransitionsBuilder`，Linux / Windows 采用 `ThudoDesktopPageTransitionsBuilder`，iOS / macOS 保留原生 Cupertino 转场。

## 4. 骨架屏与 SWR 加载规范 (`lib/core/widgets/thudo_skeleton.dart`)

- **单 Ticker 全局同步扫光**：所有骨架块包裹在 `ThudoShimmerScope` 内，共享单一 `AnimationController` 实现 $O(1)$ Ticker 开销的同步扫光。
- **通用骨架**：`ThudoSkeletonBox`、`ThudoSkeletonLine`、`ThudoSkeletonCircle`、`ThudoListSkeleton`、`ThudoMetricGridSkeleton`、`ThudoDetailDialogSkeleton`、`ThudoAppShellSkeleton`。
- **页面专属布局匹配骨架**：
  - `ThudoGlanceCardSkeleton`（16 张服务 Glance 卡片）
  - `ThudoScheduleGridSkeleton`（7 列学期课表网格）
  - `ThudoCalendarImageSkeleton`（清华校历进度环 + 校历表）
  - `ThudoGaugeWorkspaceSkeleton`（电费 / 校园卡 / 教务 / 图书馆仪表工作台）
  - `ThudoLaundryGridSkeleton`（洗衣机楼栋 + 机位网格）
  - `ThudoClassroomMatrixSkeleton`（空教室 / 体育场馆时段矩阵）
  - `ThudoFinanceTabSkeleton`（财务汇总 + 月度柱图）
  - `ThudoNewsFeedSkeleton`（信息门户新闻流 + 可选轮播横幅）
  - `ThudoSplitPaneSkeleton`（网络学堂 / 雨课堂 / 邮箱双栏工作台）
- **SWR 缓存立即可见与防遮盖原则**：
  - **缓存立即可见、永不遮盖**：本地缓存的设计初衷是让用户打开页面立即看到内容。凡是已有缓存或旧数据（`hasData` / `valueOrNull != null`），启动首屏、下拉刷新、手动刷新与后台重验证期间一律以 **100% 不透明度（`opacity = 1.0`）且完整可交互**直接渲染，**严禁**使用 `ThudoStaleOverlay` 压暗、**严禁**设 `blockInteraction: true` / `IgnorePointer` 锁死界面、**严禁**回退为骨架屏或居中加载态。
  - **非侵入式刷新反馈**：同上下文后台刷新仅通过顶部 `ThudoFixedProgressSlot`、标题栏刷新按钮转圈、`RefreshIndicator` 或状态横幅（`SwrStatusBanner` / `正在更新…`）提示进度，不遮挡、不虚化、不顶跳缓存数据。
  - **稳定 Key 就地更新**：`ThudoAnimatedSwitcher` 的 `Key` 只区分根本态（如 `loading` / `empty` / `error` / `data`），缓存数据更新为实时数据时必须保持同一 `Key`，杜绝先淡出消失再淡入的闪烁。
  - **骨架屏仅限无数据冷启动**：仅在首次无任何本地缓存且无旧数据时展示页面匹配骨架屏；Riverpod `AsyncValue.when` 统一开启 `skipLoadingOnRefresh: true, skipLoadingOnReload: true`，杜绝「已有缓存又被刷新态盖回骨架/转圈」及「顶部 `RefreshIndicator` + 页面居中转圈」双重加载。
  - **跨实体切换例外**：仅当用户显式切换到另一实体/周期（如切换学期、切换楼栋、切换场馆日期）且新目标数据尚未到达时，才允许使用轻度 `ThudoStaleOverlay`（默认 `0.86`，不阻断交互）配合顶部 `ThudoFixedProgressSlot` 提示旧目标数据即将替换。

## 5. 16 张 Glance 卡片微可视化与服务大厅 L0–L3 分层

| 层级 | 对应内容 | 视觉与布局规范 |
| :--- | :--- | :--- |
| **L0 · 实时 Bento 区** | 16 张支持 Glance 的服务（9 核心 + 7 对等） | 响应式 Bento 网格，由 `GlanceVisualSpec` 驱动专属微图（`DotMatrix` / `ArcGauge` / `ProgressRing` / `SegmentedBar` / `MetricSparkline` / `HeadlineTicker` / `StatusPulse` / `EventDate` / `ActionRequired`）；低电费/低余额 `< ¥20`、网络自助 `< ¥10` 自动触发红警态 |
| **L1 · 原生功能快捷区** | 体育、财务、学习、校园与图书馆对等静态快捷卡 | 紧凑多列卡片，单行核心说明 + 简洁动作入口 |
| **L2 · 信息门户增强区** | 原生门户工作台、活动日程、应用导航与通讯录等 | `原生` `ThudoStatusPill` 标识，淡底色横向特征卡 |
| **L3 · 免登录 WebView Ghost-Card 目录** | 信息门户及校园系统免登录直达项 | 1px 发丝边框极淡底紧凑芯片，原生重复入口标注 `网页版` 灰胶囊 + 外链微图标 |
