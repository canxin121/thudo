# THUdo 客户端全量动画与加载体验深度审查报告

> 审查日期：2026-12-14  
> 实施状态：已完成全量动效基建与全应用 71 个修改文件 + 2 个新增核心文件落地（全仓 `flutter analyze` 0 error / 0 warning）  
> 代码基线：`/home/canxin/Git/thudo_research/thudo`（`lib/` 全量 UI 源码）  
> 关联文档：[全量页面、子页面与排版布局清册](./pages-and-subpages-inventory.md) · [卡片与桌面组件清册](./cards-and-widgets-inventory.md) · [视觉优化实施计划](./cards-visual-optimization-plan.md)

---

## 执行摘要与量化基线

本次审查逐文件核查了 `thudo` 客户端 **60+ 个 UI 源码文件**（覆盖设计系统、路由主壳、认证引导流、概览与设置、课表与校历、网络学堂 5 大面板、服务中心与 9 大核心工作台、独立校园服务、教务与学业/校园生活扩展、体育预约、财务中心、THOS 办事大厅、信息门户 6 原生页、公共校园 4 页及全局弹窗），围绕 **首屏加载、局部刷新/SWR、状态切换过渡、导航/弹窗转场、图表与微交互、现有动画质量与隐患** 6 个维度形成完整诊断。

### 核心量化现状

| 指标维度 | 实测现状 | 影响评估 |
| :--- | :--- | :--- |
| **裸转圈加载点（Spinner）** | 全仓 **58 个文件** 出现 `ThudoActivityIndicator` / `CircularProgressIndicator` / `LinearProgressIndicator`，仅工作台与独立业务页就有 **100+ 处裸转圈** | 首屏与切 Tab 普遍白屏居中转圈，数据到达瞬间产生剧烈布局跳动（CLS） |
| **有效骨架屏（Shimmer/Skeleton）** | **0%**（`ThudoSkeletonBox` 与 `ServiceSkeletonBox` 均为纯静态色块 `Container`，无扫光/呼吸动画；9 大核心工作台复用率为 **0%**） | 弱网下无法区分「加载中」与「界面卡死」；概览/工作台/长尾页加载形态割裂 |
| **Motion Tokens 设计系统** | **缺失**（`lib/core/design_system/` 下无 `thudo_motion.dart`，无统一时长、曲线与降级封装） | 全仓零散硬编码 `140ms`/`180ms` 且多处漏写 `curve`（默认线性） |
| **无障碍减弱动效适配** | `MediaQuery.disableAnimationsOf` 覆盖率 **0%**（全仓 0 处调用） | 与 `docs/cards-visual-optimization-plan.md` 既有规范违背；系统开启减弱动效后呼吸灯仍持续重绘 |
| **全站弹窗进出场动效** | **大面积失效**（`showThudoDialog` 丢弃了 `showFDialog` 的 `animation` 参数） | 全应用数十处 Forui 弹窗丧失缩放+淡入进出场转场 |
| **数据可视化原语动效** | **0%**（`ThudoArcGauge`、`ThudoProgressRing`、`ThudoSegmentedBar`、`ThudoMiniSparkline`、`ThudoDotMatrix` 及财务/电费/校园卡/图书馆图表全部为纯静态绘制） | 首次渲染与筛选切换瞬间跳变，缺乏数据流动感与手势探查反馈 |
| **SWR 防白屏闭环** | 仅极少数模块（`SwrController`、部分 Glance 卡、云同步）保底旧数据；**大量页面下拉刷新、切日期、翻页或 `AsyncValue.when` 直接清屏回退转圈** | 刷新出现「顶部 `RefreshIndicator` + 页面居中转圈」双重加载且丢失滚动位置 |
| **高危动效/交互 Bug** | 检出 **8 类 P0 级缺陷**（含列表海量 `ThudoPulseDot` Ticker 风暴、WebView 进度条截断/倒退、讨论发帖先 `pop` 丢草稿、THOS 刷新强行折叠与箭头锁死、服务大厅 0 防抖搜索风暴等） | 直接造成掉帧耗电、数据丢失或明显交互断层 |

### 八大系统性根因（Root Causes）

1. **动效基础设施真空**：设计系统有颜色/圆角/间距/字体 Token，却完全缺少 Motion Tokens、统一骨架屏原语（`ThudoShimmerScope` + `ThudoSkeletonBox`）、统一折叠过渡原语（`ThudoCollapsibleSection`）和桌面/移动自适应路由（`ThudoPageRoute`）。
2. **`showThudoDialog` 参数断链**：`lib/core/widgets/thudo_forui_primitives.dart:429-433` 丢弃 `showFDialog` 提供的 `animation`，导致一处底层失误让全应用几十个弹窗全部失去过渡动画。
3. **SWR 数据层与视觉层脱节**：多数 Riverpod 页面的 `.when()` 未开启 `skipLoadingOnRefresh: true, skipLoadingOnReload: true`，手动 `StatefulWidget` 页面在切换筛选/日期/分页时习惯先执行 `_data = null; _loading = true;`，强制把已有界面清空白屏。
4. **条件挂载进度条引发全局布局跳动（CLS）**：全仓多达 15+ 处采用 `if (_refreshing) Padding(..., child: LinearProgressIndicator())` 条件插入，每次后台静默刷新起止都会把整页内容顶下/拉回 `8–12px`。
5. **全线三元硬切，极少使用隐式过渡容器**：5 顶层 Tab（`IndexedStack`）、根级认证 5 阶段状态机、主从 Split-Pane 窄屏钻取、列表 ↔ 详情切换、矩阵 ↔ 列表视图、全部折叠面板均采用 `if/else` 或 `switch` 直接替换子树，零 `AnimatedSwitcher` / `AnimatedSize` / `AnimatedRotation`。
6. **交互反馈体系分裂**：同屏内混用 3 套反馈——无悬浮/按压态的裸 `ThudoTappable`（`FTappable`）、Material `InkWell` 水波纹、零反馈裸 `GestureDetector`；同时混用原生 `showDialog`/`AlertDialog`/`CircularProgressIndicator`/`ScaffoldMessenger` 与 Forui 体系。
7. **唯一显式动画原语 `ThudoPulseDot` 被滥用且缺少隔离**：在邮箱未读、雨课堂未读、服务大厅卡片、新闻卡片、课件/讨论列表、校园网设备列表中逐行独立创建 1800ms 无限循环 `AnimationController`，既未包 `RepaintBoundary`，也未读取 `disableAnimationsOf`，造成 $O(N)$ 级常驻 Ticker 空转。
8. **既有视觉规范未闭环落地**：`docs/cards-visual-optimization-plan.md` 中明确约定的 `240ms easeOutCubic` 与 `MediaQuery.disableAnimations` 规范尚未写入底层代码，且存在 3 处未接入的孤立组件（`OverviewHeroCard`、`OverviewGlanceStrip`、`OverviewLoadingView`）。

---

## 一、统一动效设计系统与高杠杆共享基建规范

在进行逐页改造前，应优先建设以下 **7 项共享基础设施**（改 1 处即可自动覆盖全站 60%+ 页面）。

### 1.1 新增 Motion Tokens（`lib/core/design_system/thudo_motion.dart`）

| Token | 推荐值 | 适用场景 |
| :--- | :--- | :--- |
| `ThudoMotion.instant` | `Duration.zero` | `MediaQuery.disableAnimationsOf(context) == true` 降级态 |
| `ThudoMotion.fast` | `140ms` | 按钮/胶囊/筛选芯片状态色、卡片 Hover 边框提亮、微图标切换 |
| `ThudoMotion.normal` | `220ms` | Tab 切换、`AnimatedSwitcher` 淡切、折叠面板展开/收起、提示横幅显隐、SWR 透明度过渡 |
| `ThudoMotion.medium` | `280ms` | 根级认证状态切换、列表 ↔ 详情方向性滑入、周课表翻页、弹窗高度平滑调整 |
| `ThudoMotion.slow` | `460ms` | `ThudoArcGauge` / `ThudoProgressRing` 弧度入场、折线图/柱状图路径生长 |
| `ThudoMotion.shimmer` | `1350ms` | 全局共享 `ThudoShimmerScope` 扫光周期 |
| `ThudoMotion.standard` | `Curves.easeOutCubic` | 默认状态过渡、位移、展开/收起、图表入场 |
| `ThudoMotion.emphasized` | `Curves.easeInOutCubicEmphasized` | 路由级转场与重要容器形态变化 |
| `ThudoMotion.durationOf(ctx, d)` | 辅助方法 | 若 `MediaQuery.disableAnimationsOf(ctx)` 为 `true` 返回 `Duration.zero`，否则返回 `d` |

### 1.2 统一骨架屏与 Shimmer 基建（`lib/core/widgets/thudo_skeleton.dart`）

- **`ThudoShimmerScope`**：页面/壳层级单一 `AnimationController`（`1350ms` 循环）通过 `InheritedWidget` 向下广播相位，保证整屏所有骨架块扫光完全同步、Ticker 开销恒为 $O(1)$；检测到 `MediaQuery.disableAnimationsOf(context)` 或测试环境时自动降级为静态柔和底色。
- **`ThudoSkeletonBox`**：统一合并并替代现有的 `overview_states.dart:ThudoSkeletonBox` 与 `service_state_views.dart:ServiceSkeletonBox`，外包 `RepaintBoundary`。
- **4 套标准化业务骨架模板**（取代全站 100+ 处裸转圈）：
  1. `ThudoListSkeleton`：模拟左侧色条 + 双行文本 + 右侧胶囊（用于新闻、公告、作业、课件、讨论、待办、服务大厅、邮箱、教参）。
  2. `ThudoMetricGridSkeleton`：顶部 2–3 列 KPI 指标卡 + 下方列表/图表占位（用于财务、体育、教务、电费、校园卡、工作台）。
  3. `ThudoGlanceCardSkeleton`：专为 16 张 Glance 速览卡片设计的定高骨架（标题行 + 大号数值块 + 底部微图占位条），消除「文字 → 菊花 → 内容」三段高度跳变。
  4. `ThudoDetailDialogSkeleton`：定最小高度（`minHeight: 260`）的弹窗骨架（标题 + 元数据胶囊 + 4 行正文），防止居中弹窗数据到达时突然爆撑跳位。
- **防闪阈值（Debounce Show）**：对首屏缓存命中极快（`< 120ms`）的异步读取，延迟 `120–150ms` 再显示骨架/加载指示器，彻底消除本地缓存瞬时闪烁。

### 1.3 七大高杠杆共享原语改造清单

| # | 原语与源码位置 | 现状缺陷 | 改造规范 | 受益范围 |
| :-: | :--- | :--- | :--- | :--- |
| 1 | `showThudoDialog` & `ThudoDialog`<br>`lib/core/widgets/thudo_forui_primitives.dart:334-440` | `showFDialog` 回调丢弃了 `animation` 参数 | 通过私有 `_ThudoDialogAnimationScope`（`InheritedWidget`）自动将 `animation` 透传给 `ThudoDialog` / `FDialog`；对非 `FDialog` 子树显式包 `FadeTransition + ScaleTransition(0.96→1.0)` | 全应用数十处业务弹窗一次性恢复进出场动效 |
| 2 | `ThudoButton`<br>`lib/core/widgets/thudo_forui_primitives.dart:477-549` | 无内置 `loading` 态，各页自行手写导致有的丢文案、有的无转圈 | 新增 `bool loading = false`、`String? loadingLabel`，内部以 `AnimatedSwitcher` 切换 `prefix` 为 `ThudoActivityIndicator(size: 14)` 并自动禁用点击 | 登录、2FA、编辑保存、下载、提交等全部表单按钮 |
| 3 | `ThudoTappable` & `ThudoSurface`<br>`thudo_forui_primitives.dart:709-735`<br>`thudo_surface.dart:32-71` | `ThudoTappable` 裸包 `FTappable` 零 Hover/Press 反馈；且存在两套同名 `ThudoSurface` | 合并两套 `ThudoSurface`；基于 `FTappable.builder(context, states, child)` 统一增加桌面 Hover 边框/背景微提亮 + Press 轻缩（`0.985`, `100ms`），淘汰混用的 `InkWell` 与裸 `GestureDetector` | 首页卡片、服务大厅 98 张卡片、全部列表卡片 |
| 4 | `ThudoCardHeaderIconButton` & `ThudoSectionHeader`<br>`thudo_forui_primitives.dart:1229-1266`<br>`overview_components.dart:133-139` | `ThudoSectionHeader` 漏传 `loading: refreshing`；图标与转圈硬切 | 补传 `loading: refreshing`；内部用 `AnimatedSwitcher(160ms)` 配合 `Fade + Scale(0.85→1.0)` 过渡 | 概览卡片与全部带刷新按钮的区块页头 |
| 5 | 5 大数据可视化原语<br>`lib/core/widgets/thudo_visual_primitives.dart:187-909` | `ThudoArcGauge`、`ThudoProgressRing`、`ThudoSegmentedBar`、`ThudoMiniSparkline`、`ThudoDotMatrix` 全部为纯静态 `StatelessWidget` | 内部统一接入 `TweenAnimationBuilder`（`ThudoMotion.slow` / `ThudoMotion.standard`，受 `disableAnimationsOf` 控制）驱动弧度、分段宽、曲线绘制与点阵色彩变化 | 教务 GPA、培养方案、体测、体育信用、洗衣机、16 张 Glance、校历/学期进度 |
| 6 | `ThudoPulseDot`<br>`lib/core/widgets/thudo_visual_primitives.dart:912-1017` | 无 `disableAnimationsOf`、无 `RepaintBoundary`、脆弱字符串判断测试环境、长列表 $O(N)$ Ticker 空转 | 读取 `disableAnimationsOf` + `TickerMode`；包 `RepaintBoundary` + 缓存静态 `child`；列表项未读点改为静态实心点或接入页面级共享 `Animation<double>` | 彻底消除邮件/雨课堂/服务大厅/新闻/学堂/校园网列表静置耗电与掉帧 |
| 7 | `ThudoCollapsibleSection`、`SwrStatusBanner` & `ThudoPageRoute`<br>`lib/core/swr_resource.dart:435-568`<br>`lib/core/design_system/thudo_theme.dart:29-243` | 折叠全用 `if` 硬切；`SwrStatusBanner` 显隐引发布局跳动；全站裸 `MaterialPageRoute` | 抽离 `ThudoCollapsibleSection`（`AnimatedSize` + `AnimatedRotation`）；`SwrStatusBanner` 包 `AnimatedSize + AnimatedSwitcher`；在 `ThudoTheme` 配置 `pageTransitionsTheme`（桌面端 180ms 淡入+12px 微位移，移动端保留平台原生侧滑） | 全部折叠区、SWR 状态条与跨页跳转 |

---

## 二、分模块逐页深度审查清册

### 2.1 核心设计系统、路由主壳、认证流、WebView 与全局弹窗

覆盖文件：`lib/app.dart`、`lib/core/design_system/*`、`lib/core/widgets/*`、`lib/core/swr_resource.dart`、`lib/core/webview/authenticated_webview_page.dart`、`lib/features/shell/*`、`lib/features/auth/*`、`lib/features/update/app_update_dialog.dart`、`lib/features/widgets/widget_center_dialog.dart`。

| 优先级 | 维度 | 位置（文件 + 类/方法 + 行号） | 现状与问题 | 改造建议 |
| :---: | :---: | :--- | :--- | :--- |
| **P0** | 基建 | `lib/core/design_system/*`<br>`thudo_theme_extension.dart:6-127` | 缺失 `thudo_motion.dart`；全仓 `disableAnimationsOf` 覆盖率 0%。 | 建立 `ThudoMotion` 统一时长/曲线与降级 helper。 |
| **P0** | 弹窗 | `lib/core/widgets/thudo_forui_primitives.dart`<br>`showThudoDialog` (`L423-440`) | 调用 `showFDialog` 时丢弃 `animation` 参数，全应用 Forui 弹窗无进出场动画。 | 通过 `_ThudoDialogAnimationScope` 自动透传 `animation` 至 `FDialog`。 |
| **P0** | 状态切 | `lib/app.dart`<br>`ThudoApp._homeForAuthentication` (`L742, L794, L893-1231`) | 根级认证状态机在登录、2FA、校园网登录、宿舍引导、主壳 5 态间 0ms 硬切。 | 外层包 `AnimatedSwitcher(ThudoMotion.medium)`，按阶段设稳定 `ValueKey`，淡入+微位移过渡。 |
| **P0** | 首屏 | `lib/features/shell/app_loading_state.dart` (`L10-46`)<br>`app_shell.dart` (`L100-104`) | 全局首屏加载为静态居中卡片 + 36px 裸转圈 + 「正在加载」纯文本，无骨架与防闪阈值。 | 替换为匹配主壳布局的骨架屏，增加 `150ms` 防闪阈值。 |
| **P1** | 首屏 | `lib/app.dart` (`L898-932`)<br>`lib/features/auth/login_page.dart` (`L379-416`) | 冷启动恢复会话（`authentication.isLoading`）直接渲染完整 `LoginPage`，已登录用户易见「登录页闪现」。 | 冷启动恢复阶段展示轻量品牌过渡页或主壳骨架，确认未登录后再平滑切至登录页。 |
| **P1** | 刷新 | `lib/app.dart`<br>`_TunetStatusDialog` (`L2893`), `_UseregDevicesDialog` (`L3076`), `_LibrarySeatDialog` (`L3607`), `_InfoNewsDialog` (`L4077, L4288, L4809`), `_ClassroomDialog` (`L5155`) | 5 个全局快捷弹窗刷新/翻页时主动把旧数据置 `null`，反复清屏退回裸转圈并丢失滚动位置。 | 刷新保留旧数据，以顶部固定 2px 进度条 + 内容区 `AnimatedOpacity(0.55)` 过渡。 |
| **P1** | 刷新 | `lib/core/swr_resource.dart`<br>`SwrStatusBanner.build` (`L435-568`) | 4 态条件返回不同高度，后台刷新完成瞬间下方内容上跳 36–44px。 | 外包 `AnimatedSize` + 内层 `AnimatedSwitcher`。 |
| **P1** | 隐患 | `lib/core/webview/authenticated_webview_page.dart`<br>`build` (`L171-189, L516, L621-693, L702-751, L858-862`) | 1. 会话准备期同时展示顶部进度条与居中卡片双重加载，且标题栏 `Icons.sync` 静止；<br>2. `_progress == 1.0` 时 `showProgressBar` 同帧变 `false` 卸载 `TweenAnimationBuilder`，**末端 180ms 动画被截断**；<br>3. 页内跳转 `_progress` 重置为 `0.05` 引发进度条**从右向左倒退**；<br>4. 提示横幅硬插下推 WebView。 | 拆出 `_WebViewProgressBar`（到达 `1.0` 先补完再淡出；新值小于旧值直接跳设不倒退）；会话准备期只保留一处主视觉反馈；横幅包 `AnimatedSize`；状态徽章改 `AnimatedContainer` + 旋转/微缩指示器。 |
| **P1** | 刷新 | `lib/features/auth/second_factor_page.dart` (`L36-40, L128-160, L325-373`) | `_sendCode` 与 `_complete` 共用 `_localBusy`，点「发送验证码」时发送按钮仅置灰，反而是下方「完成验证」主按钮变成转圈（反馈错位）。 | 拆分 `_sending` 与 `_submitting`（对齐 `service_second_factor_dialog.dart:59-60`）。 |
| **P1** | 刷新 | `lib/features/auth/usereg_login_page.dart` (`L177-182, L386-426`) | 刷新图形验证码时先置 `_captcha = null` 且设 `gaplessPlayback: false`，引起白闪；刷新按钮无加载态。 | 保留旧图叠加半透明遮罩 + 指示器，开启 `gaplessPlayback: true` 与 `AnimatedSwitcher` 淡切。 |
| **P1** | 刷新 | `lib/features/auth/account_management_panel.dart` (`L249-258, L779-796`)<br>`login_page.dart:578-605`, `dormitory_onboarding_page.dart:451-475` 等 | 提交按钮加载态写法分裂（有的丢文案变裸圆圈，有的无转圈）；账号面板顶部刷新靠下方硬插 `LinearProgressIndicator` 顶开布局，登出按钮仅置灰。 | 全量统一至 `ThudoButton(loading: ...)`；账号面板顶部改用 `ThudoCardHeaderIconButton(loading: ...)`。 |
| **P1** | 状态切 | `lib/features/update/app_update_dialog.dart` (`L278-349, L627-712`) | 6 阶段硬切导致居中弹窗高度瞬间爆撑；下载 `LinearProgressIndicator` 阶梯硬跳。 | 状态区与按钮区外包 `AnimatedSize + AnimatedSwitcher`；下载进度改用 `TweenAnimationBuilder<double>(180ms)`。 |
| **P1** | 状态切 | `login_page.dart:379-463`, `dormitory_onboarding_page.dart:290-438`, `session_recovery_notice.dart:25-88`, `second_factor_page.dart:277-342` | 认证错误/成功横幅、宿舍选中展开楼层房间区、搜索↔区域选择、会话恢复条全部硬切。 | 统一接入 `ThudoAnimatedReveal`（`AnimatedSize + AnimatedOpacity`）与 `AnimatedCrossFade`。 |
| **P2** | 状态切 | `lib/features/widgets/widget_center_dialog.dart` (`L275-439, L584-644, L1260-1280`) | 小组件预览卡切换尺寸/壁纸/透明度/主题全静态硬切；跨 860px 断点时 Tab 索引钳位易跳变。 | `_WidgetPreviewCard` 改用 `AnimatedContainer`，尺寸布局包 `AnimatedSwitcher`；宽窄屏解耦语义 Tab 枚举。 |

---

### 2.2 概览首页（Tab 0）、顶层导航、设置页（Tab 4）与校园待办

覆盖文件：`lib/features/overview/overview_page.dart`、`pages/overview_destination_pages.dart`、`widgets/` 下全部 11 个文件。

> **孤立代码前置提示**：全仓 `lib/` 检索确认 `OverviewHeroCard`（`overview_hero_card.dart:15`）、`OverviewGlanceStrip`（`overview_glance_strip.dart:18`）与 `OverviewLoadingView`（`overview_states.dart:326`）目前均未被引用；且 `overview_hero_card.dart` 仅 1 处真实动画（`ThudoPulseDot`），其余均静态。改造前需决策「重新接入」或「清理归档」。

| 优先级 | 维度 | 位置（文件 + 类/方法 + 行号） | 现状与问题 | 改造建议 |
| :---: | :---: | :--- | :--- | :--- |
| **P0** | 导航 | `lib/features/overview/overview_page.dart`<br>`_OverviewPageState.build` (`L588-674`) | 5 顶层 Tab 直接使用 `IndexedStack`，切换 Tab 0ms 硬切（零淡入/位移）。 | 封装 `AnimatedIndexedStack`（保留 `_visited` 懒加载与 `TickerMode` 保护），激活页叠加 `180–220ms` `FadeTransition` + `4–8px` 微位移（或 `FadeThrough`）。 |
| **P0** | 刷新 | `lib/features/overview/widgets/overview_components.dart`<br>`ThudoSectionHeader.build` (`L133-139`) | **高危遗漏**：接收了 `refreshing` 但传给 `ThudoCardHeaderIconButton` 时漏传 `loading: refreshing`，导致今日课程/待办等卡片刷新时图标仅静默变灰，毫无转圈反馈。 | 立即补传 `loading: refreshing` 与 `loadingLabel`。 |
| **P0** | 首屏 | `lib/features/overview/widgets/overview_states.dart`<br>`ThudoSkeletonBox.build` (`L140-162`) | 纯静态灰块 `Container`，无 Shimmer/呼吸动画；`_OverviewLoadingRow` (`L227-263`) 所有模块共用单一行模板，与多列网格卡片结构错位。 | 统一迁移至共享 `ThudoShimmerScope` + 按场景拆分的骨架变体（课表行 / 待办行 / 服务网格 / 课程网格）。 |
| **P0** | 首屏 | `lib/features/overview/widgets/service_glance_preview.dart`<br>`_ServiceGlancePreviewState.build` (`L580-606`) | 16 张 Glance 卡片完全无骨架屏：先显纯文本 `'正在读取概况…'` → 硬切 `14px 菊花 + '读取中…'` → 硬切内容，高度连续两段跳变；且 `_syncCardWarning` (`L529-537`) 在 `build` 内用 `addPostFrameCallback` 改写告警态导致首帧后闪烁。 | 合并未就绪态为定高 `ThudoGlanceCardSkeleton`；SWR 刷新时底部状态圆点切脉冲、数据更新用 `AnimatedSwitcher` 淡切；将 `_syncCardWarning` 移至数据更新点消除首帧闪烁。 |
| **P1** | 刷新 | `lib/features/overview/overview_page.dart`<br>`_OverviewContent.build` (`L1085-1092, L1158-1161`) | `onPullToRefresh` 缺省时 fallback 调用同步 `refreshOverview()`，导致 `RefreshIndicator` 瞬间弹回不等请求结束。 | 仅传入真实异步 `Future<void> Function()`，或通过 `Completer` 监听 `data.isRefreshing` 归 `false` 再结束。 |
| **P1** | 导航 | `lib/features/overview/widgets/overview_navigation.dart`<br>`OverviewNavigationRail` (`L186-228`), `_SidebarDestination` (`L366-390`), `OverviewBottomNavigation` (`L266-299`) | 侧栏/窄轨 `AnimatedContainer(180ms)` 缺 `curve`（默认线性），图标实心/空心与字重硬切，无滑动选中指示条；跨断点切换导航形态硬切。 | 补齐 `Curves.easeOutCubic`、图标 `AnimatedSwitcher` 与文字 `AnimatedDefaultTextStyle`；侧栏/窄轨增加 `AnimatedPositioned` 3px 滑动胶囊指示条。 |
| **P1** | 状态切 | `lib/features/overview/widgets/campus_todos.dart`<br>`_CampusTodoCardState` (`L1013-1021`), `_FilterPill` (`L1416-1448`), `_CustomTodoRow` (`L1574-1677`), `_OverdueHomeworkSection` (`L1745-1835`), `CampusTodosPage` (`L2198-2213`) | 1. 首屏仅 2px 细条无列表骨架，独立待办页顶栏刷新无菊花；<br>2. 勾选待办后立即沉底重排，条目瞬间消失闪现底部且删除线无过渡；<br>3. 逾期折叠区 `if (_expanded)` 硬切、箭头硬换；<br>4. 筛选胶囊与列表硬切。 | 勾选先播 `180ms` 删除线+淡化动画，延迟 `280ms` 再沉底重排；逾期区接 `ThudoCollapsibleSection`；筛选胶囊改 `AnimatedContainer`、列表包 `AnimatedSwitcher`。 |
| **P1** | 微交互 | `lib/features/overview/widgets/overview_customization_dialog.dart`<br>`_CustomizationState.build` (`L572-639, L679-793`) | `ReorderableListView` 嵌套在 `SingleChildScrollView` 中并固定行高 `64.0 * len`，系统大字体下会裁切溢出；缺 `proxyDecorator` 拖拽抬升动效；模块顺序上下移动硬切。 | 改为 `CustomScrollView + SliverReorderableList`，补充 `proxyDecorator`（`scale: 1.02` + 阴影 + 主色边框）。 |
| **P1** | 状态切 | `lib/features/overview/widgets/overview_cards.dart` (`L1088-1102, L1254-1381`)<br>`overview_states.dart` (`L186-220`) | 行内编辑模式提示横幅、添加虚线卡、左右换位与移除全硬切；`OverviewSectionStateView` 三态切换硬切。 | 横幅用 `AnimatedSize`；`OverviewSectionStateView` 包 `AnimatedSize + AnimatedSwitcher(ValueKey(status))`。 |
| **P2** | 首屏/微交互 | `overview_destination_pages.dart` (`L441-445, L588-600`)<br>`residence_settings_dialog.dart` (`L196-224, L362-470`)<br>`overview_page.dart` (`L1273-1281, L1405-1413, L1488`) | 设置页两张相邻卡片加载态割裂（进度条 vs 纯文字）；宿舍设置弹窗开关/搜索硬切；教学周与今日课表进度条全用静态 `FractionallySizedBox`；`_OverviewCurrentWeekBadge` 在 `build` 中反复 `addPostFrameCallback`。 | 设置卡片统一 2 行轻量骨架；进度条改 `AnimatedFractionallySizedBox`；将 `recordSdkSemesterSchedule` 迁至 `ref.listen` 避免污染动画帧。 |

---

### 2.3 学期课表（Tab 1）、清华校历与网络学堂 5 大面板/弹窗（Tab 2）

覆盖文件：`lib/features/schedule/*`（3 文件）、`lib/features/school_calendar/school_calendar_page.dart`、`lib/features/learn_*`（5 文件）。

| 优先级 | 维度 | 位置（文件 + 类/方法 + 行号） | 现状与问题 | 改造建议 |
| :---: | :---: | :--- | :--- | :--- |
| **P0** | 导航 | `lib/features/schedule/semester_schedule_page.dart`<br>`_ScheduleReadyState._setWeek` (`L1022-1028`)<br>`_ScheduleWeekStripState._revealSelected` (`L1198-1215`) | 点击上一周/下一周、5×7 周历、键盘翻周、**「回到本周」全部调用 `jumpToPage` / `jumpTo` 硬跳**，破坏时间轴空间连续性。 | 跨度 `<= 3` 周时 `animateToPage(260ms, easeOutCubic)`；跨度更大时先 `jumpToPage(target ± 1)` 再 `animateToPage(target)`；水平条改为 `animateTo(240ms)`（加程序滚动锁防 `onPageChanged` 抖动）。 |
| **P0** | 刷新 | `lib/features/schedule/semester_schedule_page.dart`<br>`_showSemesterSwitcherDialog` (`L313-332`), `_retry` (`L351-356`) | **切换学期时未隔离旧学期视图**：请求返回前屏幕清晰显示旧学期课表且仍可点击打开旧 `_workspace` 编辑弹窗。 | 区分「同学期 SWR」与「跨学期 `_switchingSemester`」：跨学期切换时覆盖 `AnimatedOpacity(0.45) + AbsorbPointer` + 居中轻量指示器。 |
| **P0** | 提交态 | `lib/features/schedule/schedule_editor.dart`<br>`_ScheduleDetailsState._change` (`L1014-1029, L1280-1355`)<br>`_ScheduleManagerState._restoreEvent` (`L1473-1490, L1699-1708`) | 删除、恢复教务安排、恢复已删日程在 `_busy` 时**零加载视觉反馈**（仅禁用按钮，形同假死）；编辑保存按钮 (`L750-756`) 仅改文案无转圈。 | 统一接入 `ThudoButton(loading: ...)`；日程管理页按 `_restoringEventId` 精准让被点行的按钮转圈。 |
| **P0** | 首屏 | `lib/features/school_calendar/school_calendar_page.dart`<br>`_SchoolCalendarPageState.build` (`L289-318`) | 高清校历 `Image.memory` **无 `frameBuilder` 渐显与 `gaplessPlayback: true`**，解码期（100–400ms）白屏后突现；切换学年/学期先置 `_image = null` (`L67-75`) 清屏回退转圈。 | 加 `gaplessPlayback: true` + `frameBuilder` `AnimatedOpacity(220ms)` 淡入；切换条件保留旧图半透明过渡 + 顶部细进度条；首屏用校历比例 Shimmer 骨架。 |
| **P0** | 刷新 | `learn_announcements_page.dart:125-164`, `learn_course_homework_dialog.dart:40-71`, `learn_course_files_dialog.dart:187-221`, `learn_course_discussions_dialog.dart:55-91` | 网络学堂 4 个嵌入式面板均**缺失 `didUpdateWidget`** 响应宽屏切课；依赖换 Key 强重建会导致丢状态闪白屏。 | 统一覆写 `didUpdateWidget`，检测 `courseId` 变更后取消旧请求代际、优先 `cacheOnly` 无闪烁切换，外层用 `AnimatedSwitcher` 过渡。 |
| **P0** | 状态切 | `learn_course_homework_dialog.dart` (`L398, L418-422`)<br>`learn_course_discussions_dialog.dart` (`L472-476`)<br>`learn_announcements_page.dart` (`L649-684`) | 作业与讨论「列表 ↔ 详情」整页硬切；公告在宽屏 `embedded: true` 下仍无视配置 `push` 全屏 `MaterialPageRoute`（尽管已预留 `onBack`）。 | 列表 ↔ 详情改用方向性 `AnimatedSwitcher`（进入右侧滑入 `Offset(0.06, 0)` + 淡入）；公告 `embedded` 态改为内联详情与作业/讨论对齐。 |
| **P0** | 提交态 | `lib/features/learn_discussions/learn_course_discussions_dialog.dart`<br>`_openCreatePostDialog` (`L169-229`), `_openReplyDialog` (`L231-239`), `_NewDiscussionDialog._submit` (`L1112-1119`), `_ReplyDiscussionDialog._submit` (`L1206-1212`) | **高危丢草稿 Bug**：点击发布/回复后弹窗在 RPC 前即 `pop()` 关闭，提交期无 loading，一旦网络失败用户长文草稿直接丢失。 | 将异步 `onSubmit` 传入弹窗内部维护 `_submitting` + `PopScope(canPop: !_submitting)` + 按钮转圈，仅成功后 `pop`，失败留原弹窗提示错误。 |
| **P1** | 首屏/刷新 | 课表 `_ScheduleLoading` (`L775-827`)；学堂作业 (`L431, L690`)、课件 (`L222, L484`)、讨论 (`L92, L444`)、公告 (`L594, L904, L1957, L2714`)、学期时间线 (`L46-55`) | 课表骨架静态且与 7 列网格错位；学堂 4 面板首屏全裸 Spinner；课件/讨论刷新直接置空清屏（讨论保态刷新反而零指示）；公告切课先清空再读缓存引发 1 帧闪屏；内嵌图加载高度从 `140` 突跳至 `360`；学期时间线未向 `ServiceActionDialog` 传 `peekCached`/`refresh`。 | 接入 `LearnListSkeleton` / `LearnDetailSkeleton`；刷新与切课改为 SWR 保留旧态；内嵌图包 `AnimatedSize` + `frameBuilder` 淡入；时间线补齐 SWR 回调。 |
| **P1** | 布局跳动 | 课表更新提示 (`L1062-1066`)、公告顶部进度条 (`L817-818`)、课件分类栏与下载进度 (`L540-671`)、`schedule_editor.dart` 表单折叠与课程分组 (`L418-706, L860, L1679-1725`) | 条件插入 `LinearProgressIndicator` / 提示条 / 分类栏造成 12–22px 布局跳动；节次快选↔自定义时间、按周重复 18 周矩阵、课程分组折叠全硬切。 | 进度条改固定 2px 槽位或顶部叠层；分类栏/提示条/折叠区统一接 `AnimatedSize` + `AnimatedRotation`。 |
| **P1** | 弹窗/微交互 | `school_calendar_page.dart` (`L63-65, L301-316`)<br>`learn_announcements_page.dart` (`L2646-2707`)<br>`learn_term_calendar_dialog.dart` (`L424-559, L629-649`) | 校历重置缩放硬切且缺双击缩放；公告图片放大弹窗缺 `Hero`、双击缩放与暗黑适配；学期日历「导出/复制 .ics」共用 `_busy`，点「复制」反而是「导出」按钮转圈。 | 校历用 `AnimationController + Matrix4Tween` 平滑复位并加双击缩放；图片弹窗加 `Hero` Lightbox；日历导出拆分为 `_IcsAction? _activeAction`。 |
| **P1** | 性能隐患 | `lib/features/schedule/semester_schedule_page.dart`（5×7 周历与网格 `CustomPainter`）<br>`learn_course_files_dialog.dart:811`, `learn_course_discussions_dialog.dart:641` | 课表缩略周历/网格绘制存在频繁重绘开销；课件与讨论列表每个新项各建独立常驻 `ThudoPulseDot` Ticker。 | 精确实现 `shouldRepaint` 字段对比并加 `RepaintBoundary`；列表未读点降级为静态高亮圆点或共享动画相位。 |

---

### 2.4 服务中心目录（Tab 3）、9 大核心工作台与通用服务组件

覆盖文件：`service_catalog_page.dart`、`service_workspace_page.dart`、`service_workspace_content.dart`、`service_detail_page.dart`、`service_visual_components.dart`、`library_seat_browser.dart`、`services/widgets/*`（10 文件）。

| 优先级 | 维度 | 位置（文件 + 类/方法 + 行号） | 现状与问题 | 改造建议 |
| :---: | :---: | :--- | :--- | :--- |
| **P0** | 首屏 | `service_state_views.dart` (`L182-297`)<br>`service_workspace_content.dart`（19+ 处裸转圈：`L280, L2227, L2258, L2312, L2906, L3081, L3251, L3726, L3803, L3954, L4003, L4340, L4493, L4784, L5983, L7018, L7347, L8586, L8658`） | `ServiceSkeletonBox` 为静态无动画灰块，且 **9 大核心工作台复用率 0%**，首屏全退化为白屏居中/卡片裸转圈。 | 接入共享 `ThudoShimmerScope`，用 3 套工作台骨架模板替换全部 19+ 处裸转圈与 `_WorkspaceSectionLoadingCard`。 |
| **P0** | 首屏 | `lib/features/services/service_workspace_page.dart` (`L167, L184, L397-400`) | 即使已明确传入 `initialService`，进入工作台仍被 `_loading` 全屏阻塞直到 `loadCatalog()` 返回。 | 存在 `initialService` 时首帧直接渲染目标工作台壳体与骨架，异步补齐目录列表。 |
| **P0** | 首屏 | `service_workspace_content.dart`<br>`WorkspaceLibrarySeatView` (`L5123-5859`, 置空点 `L5309, L5349, L5388, L5454`) | 图书馆座位存在 **5–6 级串行瀑布请求**（初始化→楼层→区域→时段→座位→插座），每步均置空 `_availability`/`_seatResult`，主区仅剩 2px 进度条和大片空白。 | 引入上次选择路径缓存 + 并发预取；切换条件保留旧图半透明占位，首屏用仪表+网格骨架。 |
| **P0** | 刷新 | `service_workspace_content.dart`<br>`WorkspaceInfoNewsView._openDetail` (`L6516-6741, L7346-7347`) | **点击资讯详情先将列表页清空为全屏转圈**，加载完才 push 详情页，视觉上下文瞬间丢失。 | 点击后立即 push 详情页（携带标题/时间/来源即时渲染头部），详情页内展示正文骨架异步加载。 |
| **P0** | 刷新 | `service_workspace_content.dart`（校园卡 `L2856`、门户翻页/个人 `L6238, L6298`、空教室 `L7797`）<br>`service_action_views.dart` (`L250-307`)、`service_workspace_content.dart` (`L2347, L3289, L3790, L4063, L4822, L6479, L7585`)、`library_seat_browser.dart` (`L207, L405`)、`service_catalog_page.dart` (`L341, L607`) | 切日期/翻页/切楼宇主动置 `null` 抹除旧内容；多达 12+ 处条件挂载 `LinearProgressIndicator` 造成每次静默刷新上下 `10px` 跳动。 | 全部采用「Stale-While-Switching」（保留旧数据 + `AnimatedOpacity(0.55)`）；进度条全部改为固定 2px 槽位或 `Stack` 叠层。 |
| **P0** | 状态切 | `service_workspace_content.dart`<br>`_WorkspaceCourses._buildMasterDetail` (`L1446`), `LearnCourseDetailPage` (`L1092`) | 网络学堂切换「作业/公告/资料/讨论」子 Tab 直接销毁重建子视图，导致每次切换反复转圈。 | 同一课程下 4 个子 Tab 改用懒加载 `IndexedStack` 保活，切课程时按 `ValueKey(courseId)` 做 `AnimatedSwitcher` 淡切。 |
| **P0** | 状态切 | `lib/features/services/service_catalog_page.dart`<br>`_UnifiedServiceTilesGridState` (`L835-952`), 搜索 (`L298-313`), `_RecentlyUsedStrip` (`L315-323`), 主体切换 (`L358-395`) | 搜索框无防抖逐字同步重排全量服务；「展开其余 N 项」与最近使用条全线硬切。 | 搜索加 `180ms` 防抖；展开/收起包 `AnimatedSize(260ms)` + `AnimatedRotation`；结果/空态切用 `AnimatedSwitcher`。 |
| **P0** | 导航 | `lib/features/services/widgets/service_feature_frame.dart`<br>`ServicePageActionsState._publish` (`L244-246`), `_ServiceReadMetadataState._publish` (`L286-295`), `ServicePageHost` (`L161`) | 依赖首帧后 `addPostFrameCallback` 向顶栏注入按钮和元数据，导致推页首帧缺按钮、第 2 帧突然弹出挤压标题（1-frame pop-in flash）。 | 通过构造函数或同步 Inherited 状态传递初始 toolbar actions / metadata，按钮区预留固定宽度。 |
| **P0** | 微交互 | `service_catalog_page.dart`（`L620-642, L724-757, L979, L1316-1382`）、`service_card.dart` (`L206, L405`) | 同屏混用 3 套按压反馈：Bento 核心卡裸 `FTappable` 零反馈、最近/门户卡 `InkWell` 水波纹、状态条重试裸 `GestureDetector` 零反馈。 | 统一收敛到升级后的 `ThudoTappable` / `ThudoSurface` 悬停+按压微交互。 |
| **P1** | 图表 | `service_visual_components.dart` (`ElectricityMeterGauge`, `L1542-1738`)<br>`electricity_payment_trend.dart` (`L30-279`)<br>`campus_card_balance_trend.dart` (`L39-278`)<br>`library_seat_browser.dart` (`_LibrarySemiGaugePainter`, `L785-954`)<br>`service_workspace_content.dart` (空教室 6 节次条 `L7883-7963`) | 4 大核心图表全部纯静态 `CustomPaint` / `FractionallySizedBox`，无入场/切换缓动，且电费与校园卡折线图缺少触控/悬停数值探查（Tooltip Scrubbing）。 | 仪表类接入 `TweenAnimationBuilder<double>(480ms, easeOutCubic)`；折线图用 `PathMetric.extractPath` 做路径描绘入场并增加手势/悬停高亮气泡。 |
| **P1** | 刷新/状态 | 校园网缺 SWR (`L3410, L8825`)；校园卡首屏串行 (`L2599-2609`)；门户/空教室缺下拉刷新；门户收藏/图书馆取消预约/校园网下线无乐观更新；教务考试 (`L4465`)、图书馆筛选 (`L393`)、空教室 42 槽位 (`L8537`) 折叠硬切；`service_workspace_page.dart:315` 前台静默刷新失败清空整个 `_feature`；仅存 2 处 `AnimatedContainer` (`L1557, L1644`) 缺 `curve`。 | 校园卡改 `Future.wait` 并发；校园网接入 SWR；补齐 `RefreshIndicator`；折叠统一接 `ThudoCollapsibleSection`；前台刷新失败保留旧 `_feature` 仅弹轻提示；补齐 `Curves.easeOutCubic`。 |

---

### 2.5 独立校园服务、洗衣机、雨课堂、P2 视图、教务与学业/校园生活扩展

覆盖文件：`laundry_page.dart`、`yuketang_read_page.dart`、`extra_campus_services_page.dart`、`p2_campus_read_views.dart`、`cloud_sync_dialog.dart`、`registrar_read_pages.dart`、`academic_extra_page.dart`、`campus_life_extra_page.dart`（8 文件共 ~2.58 万行，含 50+ 处裸转圈）。

> **源码位置说明**：体测成绩（`_PhysicalExamTab`）与学籍证件照隐私解锁（`_ZhjwStudentPhotoBody`）实际位于 `academic_extra_page.dart`（6 Tab）；`campus_life_extra_page.dart`（5 Tab）包含教参检索、研讨间、宿舍订水、教室借用与历史评教。

| 优先级 | 维度 | 位置（文件 + 类/方法 + 行号） | 现状与问题 | 改造建议 |
| :---: | :---: | :--- | :--- | :--- |
| **P0** | 首屏 | `p2_campus_read_views.dart`（12 处：`L534, L1406, L1524, L1635, L2172, L2439, L3175, L3347, L3680` 等）<br>`extra_campus_services_page.dart`（11 处：`L627, L900, L1036, L1209, L1460, L1575, L2655, L3728, L4864, L5079, L5443`）<br>`academic_extra_page.dart`（11+ 处：4 Tab `_LoadingCard` + Tab5/6 共 10 处 `_ZhjwLoadingInline`）<br>`campus_life_extra_page.dart`（7 处：5 Tab `_StatusCard` + 弹窗）<br>`laundry_page.dart` (`L222, L265, L563`), `yuketang_read_page.dart` (`L462, L772, L1238, L1375`), `registrar_read_pages.dart` (`L2175`) | 8 个文件**骨架屏覆蓋率 0%**；并存在 3 处混用原生 Material `CircularProgressIndicator`（`registrar_read_pages.dart:2177`、`extra_campus_services_page.dart:5082`、`academic_extra_page.dart:4168`）；雨课堂分页加载更多 (`L846-850`) 仅改文字无指示器。 | 统一接入 `ThudoListSkeleton` / `ThudoMetricGridSkeleton` / `ThudoDetailDialogSkeleton`；清除 3 处原生 `CircularProgressIndicator`。 |
| **P0** | 刷新 | `laundry_page.dart` (`L263-284`)<br>`academic_extra_page.dart`（全 6 Tab 及 10 处 `_Zhjw*Body`）<br>`campus_life_extra_page.dart`（全 5 Tab） | 全部 Riverpod `AsyncValue.when()` **漏设 `skipLoadingOnRefresh: true, skipLoadingOnReload: true`**，下拉刷新/切楼栋/翻页瞬间清屏变裸转圈，形成「双重转圈 + 整屏闪烁 + 滚动归零」。 | 全量 `when()` 开启 `skipLoadingOnRefresh: true, skipLoadingOnReload: true`，加载期间保留旧视图并以顶部细条 + `AnimatedOpacity(0.55)` 表达重查态。 |
| **P0** | 刷新 | `lib/features/registrar/registrar_read_pages.dart`<br>`_RegistrarGradesActionDialogState` (`L130-139`), `_RegistrarExamsActionDialogState` (`L274-283`) | 切换学期通过 `ValueKey('...-$_reloadEpoch')` 强行销毁重建整个 `ServiceActionDialog` 并禁用 `peekCached`，丢失滚动位置且强刷转圈。 | 移除 `_reloadEpoch` 对 `ValueKey` 的耦合，改由 `didUpdateWidget` 响应学期切换并优先命中缓存。 |
| **P0** | 状态切 | `lib/features/services/yuketang_read_page.dart` (`L355-376, L1362-1412`)<br>`lib/features/services/p2_campus_read_views.dart` (`L3782-3792`) | 雨课堂顶部用户信息横幅异步返回后凭空插入，将整页分栏下推 ~56px；单节课件 PPT 加载后硬撑开；雨课堂与清华邮箱窄屏（`< 760px`）列表 ↔ 详情 0ms 硬切。 | 顶部横幅预留高度或包 `AnimatedSize`；窄屏主从钻取改用方向性 `AnimatedSwitcher`（`SlideTransition(±0.08)` + `FadeTransition`）。 |
| **P0** | 弹窗 | `registrar_read_pages.dart:953`<br>`academic_extra_page.dart:1379, L1655, L3530, L3541` | 混用原生 `showDialog` / `AlertDialog` / `ScaffoldMessenger.showSnackBar`，与 `showThudoDialog` / `showThudoToast` 转场曲线和视觉割裂。 | 全量迁移至 `showThudoDialog` + `ThudoDialog` 与 `showThudoToast`。 |
| **P0** | 性能/布局 Bug | `p2_campus_read_views.dart:3234`（每封未读邮件 1 个 `ThudoPulseDot`）<br>`yuketang_read_page.dart:895, L1659`（把静态「未读/待提交」标为 `isLive = true` 挂载大量 `ThudoPulseDot`）<br>`cloud_sync_dialog.dart:615`（常态 `isConnected` 下永久循环脉冲）<br>`extra_campus_services_page.dart:568, L587-592`（`campusExtras` 分支**双层 `ListView` 嵌套**） | 列表内海量独立 `AnimationController` 60/120fps 空转耗电；`campusExtras` 存在潜在无界高度与嵌套滚动冲突。 | 邮件与雨课堂「未读/待提交」改为静态圆点，仅直播中/同步中/洗衣运行中启用脉冲；云同步改为 `animate: isSyncing`；`campusExtras` 移除内层 `ListView` 直接返回 `Column`。 |
| **P1** | 刷新/风暴 | `yuketang_read_page.dart` (`L176, L208`), `p2_campus_read_views.dart` (`L534, L1406, L2172, L2827`), `extra_campus_services_page.dart` (`L4864, L5443`)<br>`academic_extra_page.dart` (`_ZhjwExpandableCardState.didChangeDependencies`, `L4547-4553`) | 手动 `bool _loading` 刷新清空旧列表；学业扩展 Tab 5/6 在宽屏（`>= 960px`）默认展开全部 6 张卡，瞬间触发 5 路并发请求与 5 次级联高度重排。 | 改造为 `(_loading && items.isEmpty)` 才显示骨架；宽屏仅默认展开前 1–2 张核心卡，其余按需懒加载。 |
| **P1** | 状态切 | `academic_extra_page.dart`（证件照解锁 `L4807-4982`、10 张折叠卡 `L4607-4623`、成绩子视图 `L2007-2226`）<br>`cloud_sync_dialog.dart`（Diff 展开 `L1110-1143`、弹窗高度跳变 `L633-746`）<br>`extra_campus_services_page.dart`（借阅历史折叠 `L3876`、宽屏单栏突切双栏 `L3517`）<br>`registrar_read_pages.dart`（日程切日与条件「今天」按钮 `L643-692`） | 证件照点击预览/隐藏瞬间跳高塌缩；全部折叠卡硬显隐且箭头硬切；异步弹窗缺少 `minHeight` 与 `AnimatedSize` 导致居中跳位；`DiscoverLibraryAccountDialog` 数据到达瞬间从单栏硬切 3:2 双栏。 | 证件照加 `ImageFiltered` 磨砂渐变解码 + `AnimatedSize`；折叠卡接 `ThudoCollapsibleSection`；异步弹窗包 `AnimatedSize` + 骨架 `minHeight`；「今天」按钮常驻改禁用态。 |
| **P1/P2** | 图表/微交互 | `registrar_read_pages.dart` (`_RegistrarGpaArcPainter`, `L1254-1454`)、`laundry_page.dart`（星标 `L375`、运行进度条 `L1369`）、`extra_campus_services_page.dart`（校车站点高亮 `L1876-1995`）、`campus_life_extra_page.dart`（订水卡片选中 `L1997`）、`p2_campus_read_views.dart`（海报 `Image.network` `L2486`） | GPA 弧形表与全部进度条静态绘制；星标/站点高亮/卡片选中无 `AnimatedContainer` 或弹性缩放；海报图无 `frameBuilder` 淡入。 | 底层原语补齐 `TweenAnimationBuilder`；选中态换 `AnimatedContainer(160ms)`；星标加 `ScaleTransition`；图片补 `frameBuilder` 淡入。 |

---

### 2.6 体育预约、财务中心、THOS 办事大厅、信息门户 6 页与公共校园 4 页

覆盖文件：`sports_page.dart`、`finance_page.dart`、`thos/*`（3 文件）、`info_portal/*`（6 文件）、`public_campus/*`（4 文件）（15 文件共 76+ 处加载点）。

| 优先级 | 维度 | 位置（文件 + 类/方法 + 行号） | 现状与问题 | 改造建议 |
| :---: | :---: | :--- | :--- | :--- |
| **P0** | 性能/搜索 | `lib/features/info_portal/info_service_hall_page.dart`<br>`_buildAllServicesTab` (`L431`) → `_fetchSearchTips` (`L149-190`) | **零防抖搜索风暴**：每次按键（含拼音组合态）直接发网络请求，连打 6 字触发 6–15 次请求且联想弹层高频闪烁。 | 增加 `250–300ms` `Timer` 防抖并在 `dispose` 取消；拼音 `composing.isValid` 时跳过请求。 |
| **P0** | 性能 | `info_service_hall_page.dart` (`L1003, L1074`)<br>`info_news_page.dart` (`L898`) | 服务大厅与新闻列表每张卡片独立挂载 `ThudoPulseDot`，同屏 15–30 个 60fps Ticker 导致滚动掉帧与耗电。 | 列表卡片改为静态状态圆点或页面级共享单 Ticker 相位。 |
| **P0** | 刷新 | `lib/features/thos/thos_pending.dart` (`L86-90`)<br>`lib/features/thos/thos_services.dart` (`L197-198`) | 优先判断 `if (value.isLoading)` 未检查 `value.hasValue`，下拉/手动刷新时**直接销毁已有列表清空白屏**（严重反 SWR）。 | 改为 `if (value.isLoading && value.valueOrNull == null)` 才渲染骨架，刷新期保留旧列表 + 顶部细进度条。 |
| **P0** | 交互 Bug | `lib/features/thos/thos_pending.dart`<br>`_TaskTile.build` (`L335-360`) | **折叠箭头锁死 Bug**：自定义 `ExpansionTile.trailing` 放入静态 `Icons.expand_more_rounded`，展开后箭头永不旋转。 | 改为 `StatefulWidget` 监听 `onExpansionChanged`，对箭头包裹 `AnimatedRotation(turns: _expanded ? 0.5 : 0, duration: 200ms)`。 |
| **P0** | 状态 Bug | `lib/features/thos/thos_task_lists.dart`<br>`_buildCategorySection` (`L350`), `_TaskRowState` (`L447-455, L625-635`) | **刷新强制折叠 Bug**：`ValueKey('${result.generatedAt}:${task.id}')` 拼接了每次刷新都变化的时间戳，导致刷新后所有展开卡片瞬间塌陷折叠并重拉步骤。 | 将 Key 修正为稳定 `ValueKey(task.id)`，保留展开状态与已缓存步骤。 |
| **P1** | 首屏/跳动 | 全部 15 文件首屏（`sports:527`, `finance:229/639/1327/3645`, `thos:88/197`, `info_news:328/569/708/738`, `info_events:946`, `info_workbench:379`, `public_campus` 4 页）<br>`info_department_page.dart:349`, `info_news_page.dart:309-350` | 全部缺少骨架屏；部门页轮播图与新闻页 Banner 未就绪时返回 `SizedBox.shrink()`，加载完瞬间撑开顶部 140–200px 极易造成误触。 | 接入 `ThudoMetricGridSkeleton` / `ThudoListSkeleton`；轮播与 Banner 保留固定纵横比骨架占位或包 `AnimatedSize`。 |
| **P1** | 刷新 | 体育 4 区 (`sports_page.dart:527, 1673, 2084, 2510`)、财务 4 Tab (`finance_page.dart:229, 639, 1327, 3645`)；信息门户与公共校园 7 页（`info_department`, `info_news`, `info_events`, `info_portal_directory`, `info_service_hall`, `campus_webview_hub`, `ecollection`, `hospital_medicine`, `phonebook`） | 体育/财务切换条件、日期、分页未开 `skipLoadingOnReload`，旧数据蒸发；信息门户与公共校园 7+ 页完全缺失 `RefreshIndicator` 下拉刷新且手动刷新清屏。 | 体育/财务开启 SWR `skipLoadingOnReload/Refresh`；门户与公共校园补齐 `RefreshIndicator.adaptive` 并拆分 `_initialLoading` 与 `_revalidating`。 |
| **P1** | 状态切 | `sports_page.dart`（矩阵↔列表 `L579-605`、6 处折叠面板 `L748, L1783, L2195, L2479` 等）<br>`info_news_page.dart`（4 Tab `switch` 丢滚动位置 `L294`、AI 翻译无正文占位加载且结果顶推原文 `L1112, L1239, L1348`）<br>`info_portal_directory_page.dart` (`L432, L1581`)、`info_service_hall_page.dart` (`L353, L515, L769`)、`info_events_page.dart` (`L812`)、`info_workbench_page.dart` (`L231, L1355, L1608`)<br>`phonebook_page.dart`（三级钻取 `L697, L816, L966`） | 矩阵↔列表硬切；AI 翻译仅顶部按钮转 14px 小圈，译文返回后把正文顶出视口；多 Tab `switch` 丢失滚动态；电话簿三级下钻零方向感。 | 矩阵↔列表用 `AnimatedSwitcher`；AI 翻译区常驻 `AnimatedSize`（翻译中显示 3 行 Shimmer 占位卡，完成淡入译文）；多 Tab 改 `IndexedStack`；电话簿钻取用方向性 `SlideTransition + FadeTransition`；折叠全接 `ThudoCollapsibleSection`。 |
| **P1** | 弹窗/按钮 | `sports_page.dart` (`L258, L351, L3048`), `info_events_page.dart` (`L374, L443, L1486`), `info_workbench_page.dart` (`L90`), `info_portal_directory_page.dart` (`L315`), `info_service_hall_page.dart` (`L231, L262, L690`) | 同页混用 `showThudoDialog` 与原生 `showDialog`；活动附件点击无 loading 易重复点；服务大厅打开/跳转/加载更多仅变文字无指示器。 | 弹窗全收口至 `showThudoDialog`（移动端 Sheet 语义用 `showModalBottomSheet`）；异步按钮统一补 `ThudoButton(loading: ...)`。 |
| **P1/P2** | 图表/微交互 | `finance_page.dart`（`_MonthlyStackedBarChart`, `L2182-2414`；发票下载结果区 `L1669`）<br>`ecollection_page.dart`（首屏预拉 4 路 `L213`、`_LetterCapsule` `L785`）<br>`phonebook_page.dart`（复制提示混用 `ScaffoldMessenger` `L330`）<br>`info_news_page.dart:2019` & `info_events_page.dart:2636`（缩略图裸 `Image.network`） | 财务月度堆叠柱图全静态无生长动画与点击 Tooltip；电子馆藏首屏并发拉取不可见 Tab；电话簿未复用通讯录的「已复制」绿色 `AnimatedContainer` 微反馈；新闻/活动缩略图无淡入。 | 堆叠柱图接入 `TweenAnimationBuilder` 自底向上错峰生长 + 点击/悬停金额气泡；馆藏数据库 Tab 改为懒加载；复用复制胶囊并统一 `showThudoToast`；缩略图加 `frameBuilder` 220ms 淡入。 |

---

## 三、高危缺陷专项台账（建议最先止血）

以下 **10 项 P0 级问题** 直接导致全站无动效、白屏闪烁、静置耗电或功能 Bug，修复成本低、收益极大：

1. **`showThudoDialog` 丢弃 `animation` 参数**（`thudo_forui_primitives.dart:429-433`）→ 1 处修复，全应用弹窗恢复进出场动效。
2. **`ThudoSectionHeader` 漏传 `loading: refreshing`**（`overview_components.dart:133-139`）→ 1 行修复，概览卡片恢复刷新转圈反馈。
3. **`ThudoPulseDot` 列表 Ticker 风暴与无障碍缺失**（`thudo_visual_primitives.dart:912-1017` 及邮箱/雨课堂/服务大厅/新闻/学堂/校园网列表调用点）→ 消除静置 GPU 耗电与滑动掉帧。
4. **`info_service_hall_page.dart` 搜索联想零防抖**（`L149-190, L431`）→ 消除每次按键 6–15 次并发请求风暴。
5. **`learn_course_discussions_dialog.dart` 发帖/回复先 `pop()` 再发请求**（`L169-239, L1112, L1206`）→ 消除提交无 loading 与失败丢草稿事故。
6. **`thos_pending.dart` 折叠箭头锁死 + 刷新清屏**（`L86-90, L335-360`）与 **`thos_task_lists.dart` 刷新强制折叠**（`L350` `ValueKey(generatedAt)`）。
7. **`service_workspace_content.dart` 信息门户点详情清空列表页**（`L6516-6741, L7346`）与 **条件 `LinearProgressIndicator` 10px 跳动**（全仓 15+ 处）。
8. **`authenticated_webview_page.dart` 进度条末端动画截断 + 跳转进度倒退**（`L171-189, L516, L621-646`）。
9. **`semester_schedule_page.dart` 跨学期切换未隔离旧课表**（`L313-356`）与 **周次切换/`回到本周` 全量 `jumpToPage`**（`L1022-1028`）。
10. **`extra_campus_services_page.dart` `campusExtras` 双层 `ListView` 嵌套**（`L568, L587-592`）与 **`overview_customization_dialog.dart` 固定 `64px` 行高大字体裁切**（`L679-793`）。

---

## 四、分阶段实施路线图与验收标准

### Phase 1：动效基建与 P0 止血（最高 ROI，建议优先合入）
- 新建 `lib/core/design_system/thudo_motion.dart`（Motion Tokens + `durationOf` 无障碍降级）与 `lib/core/widgets/thudo_skeleton.dart`（共享相位 `ThudoShimmerScope` + 4 套业务骨架模板）。
- 修复 `showThudoDialog` 动效参数透传、`ThudoSectionHeader` 漏传 `loading`、`ThudoPulseDot`（`disableAnimationsOf` + `RepaintBoundary` + 清理列表滥用）、`ThudoButton(loading: ...)`、合并双套 `ThudoSurface` 并补齐 `ThudoTappable` Hover/Press 反馈。
- 修复专项台账中的功能/性能 P0 Bug（讨论发帖保草稿、THOS 刷新 SWR/箭头/Key、服务大厅搜索防抖、信息门户点详情不清屏、WebView 进度条、双层 `ListView`、课表跨学期隔离与 `animateToPage`）。

### Phase 2：首屏加载与骨架屏全面替换
- 全局首屏 `ThudoLoadingState`、概览 16 张 `ServiceGlancePreview`、课表 `_ScheduleLoading`、校历高清图 `frameBuilder` 淡入、网络学堂 4 面板（同步补 `didUpdateWidget`）。
- 9 大核心工作台替换 19+ 处裸转圈，解除 `ServiceWorkspacePage` 的 `initialService` 阻塞，优化图书馆 6 级串行瀑布。
- 独立业务页（洗衣机、雨课堂、P2 视图、教务、学业/生活扩展、体育、财务、THOS、信息门户、公共校园）全面切换至骨架屏并清零原生 `CircularProgressIndicator` / `showDialog` 混用。

### Phase 3：状态过渡、SWR 闭环与路由转场
- 顶层 5 Tab 升级为 `AnimatedIndexedStack`；根级认证 5 阶段接入 `AnimatedSwitcher`；`ThudoTheme` 配置桌面/移动自适应 `pageTransitionsTheme`。
- 全量 Riverpod `when()` 补齐 `skipLoadingOnRefresh: true, skipLoadingOnReload: true`；手动刷新页与切换日期/分页/楼栋全面改用 `Stale-While-Switching`；全仓 15+ 处条件 `LinearProgressIndicator` 改为固定槽位或顶部叠层；门户与公共校园 7+ 页补齐 `RefreshIndicator.adaptive`。
- 列表 ↔ 详情（作业、讨论、雨课堂、邮箱、电话簿三级钻取）接入方向性 `AnimatedSwitcher`；全部折叠面板（待办逾期、学堂/教务/体育/门户/服务目录展开）统一收敛到 `ThudoCollapsibleSection`；AI 翻译区补齐 Shimmer 占位与 `AnimatedSize`。

### Phase 4：数据可视化动效、微交互精修与代码清理
- 底层 5 大可视化原语（`ThudoArcGauge`、`ThudoProgressRing`、`ThudoSegmentedBar`、`ThudoMiniSparkline`、`ThudoDotMatrix`）全部补齐 `TweenAnimationBuilder` 入场与更新插值。
- 电费仪表/趋势图、校园卡余额曲线、图书馆半圆仪表、财务月度堆叠柱图补齐入场动效与悬停/触控 Tooltip Scrubbing；校历与公告图片补齐双击缩放与 `Hero` Lightbox。
- 补齐剩余微交互（待办勾选延迟沉底、自定义排序 `SliverReorderableList + proxyDecorator`、小组件预览 `AnimatedContainer`、新闻/活动/海报图片 `frameBuilder` 淡入），并决策处理 3 处孤立组件（`OverviewHeroCard`、`OverviewGlanceStrip`、`OverviewLoadingView`）。

### 工程验收清单（Definition of Done）
- [ ] **无障碍合规**：系统开启「减弱动态效果」（`MediaQuery.disableAnimationsOf(context) == true`）时，所有时长归零、Shimmer 退化为静态柔和底色、`ThudoPulseDot` 停止 Ticker 保持静态圆点。
- [ ] **测试兼容**：所有无限循环动画（Shimmer、PulseDot）均支持 `TickerMode` 暂停与 Widget Test `pumpAndSettle` 安全降级；离线 Flutter 契约回归 `python3 tools/flutter_lifecycle_check.py` 通过。
- [ ] **零布局跳动（Zero CLS）**：后台 SWR 刷新、进度条显隐、提示横幅切换不引起整页垂直跳动；已有数据在下拉刷新或条件切换时不清空闪白。
- [ ] **静置性能**：任意列表页（邮箱、雨课堂、新闻、服务大厅、校园网）静置时不存在 $O(N)$ 个常驻 60fps `AnimationController`；自定义 `CustomPainter` 均精确实现 `shouldRepaint` 并合理使用 `RepaintBoundary`。
