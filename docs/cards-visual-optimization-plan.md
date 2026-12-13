# THUdo 卡片与桌面小组件视觉优化设计架构规范

> 文档基准：对齐 [`docs/cards-and-widgets-inventory.md`](./cards-and-widgets-inventory.md)（2026-12-14）  
> 实施状态：**✅ 已全量合入 `main`**（2026-12-14，一期 `5d3916e`..`82240af` + `e0fa876` / `d44c361`，二期全量长尾页 `d5d3518`..`ddb6a55`，三期全库收官与 `471cb8b` 新增区块 `57b019d`..`e86e972`）  
> 目标范围：共享视觉原语与 Design Tokens 收敛、首页「概览」卡片升级、服务大厅与 16 张 Glance 卡片重构、10 个原生桌面小组件与小组件中心升级、以及 7 个高频功能页视觉焕新。  
> 设计原则：**信息密度不降、扫描路径更短、数字排版对齐（Tabular Figures）、状态语义统一、弱网/离线/报错隔离不退化**。

---

## 一、共享视觉原语与 Token 收敛

当前各模块存在大量局部重复实现的圆角徽章、左侧竖条（`IntrinsicHeight + Row + Container`）、3.5px 通用微型进度条、空态与报错块。本轮先收敛 **12 个共享视觉原语** 与 **4 组核心 Design Tokens**，作为全端卡片升级的唯一底座。

### 1.1 核心 Design Tokens 收敛

| Token 维度 | 规范定义 | 适用范围 |
| :--- | :--- | :--- |
| **语义色阶（Semantic Tone）** | `brand`（清华紫主色）、`success`（翡翠绿：空闲/在线/正常）、`warning`（琥珀黄：24h–48h 临期/偏低/部分忙碌）、`danger`（绯红：已逾期/退回/低额预警 `<¥20` 或 `<¥10`/考试当日）、`info`（钴蓝：未读/进行中）、`neutral`（石板灰：缓存/次要元数据） | 全量 `ThudoStatusPill`、左竖条、进度环、小组件主题 |
| **数字排版（Numeric Type）** | 所有金额（`¥XX.XX`）、倒计时、GPA、学分、余量比（`A / B`）、周次、时间段统一启用 `FontFeature.tabularFigures()`，避免刷新跳动 | Hero 倒计时、16 张 Glance、财务/教务/体育 KPI、原生小组件 |
| **表面层级（Elevation L0–L3）** | **L0** 焦点卡/Bento 主卡（`radius 16`, 轻描边 + 微妙主色光晕）；**L1** 标准业务卡（`radius 14`, `ThudoSurface` 默认态）；**L2** 增强入口卡（`radius 12`, 淡底色强调）；**L3** Ghost Card 轻目录卡（`radius 10`, 1px 发丝边框 + 透明/极淡底，点击态微亮） | 首页概览、服务大厅 L0–L3 分层、二级详情页 |
| **动效与无障碍（Motion）** | 脉冲点与进度过渡默认 `240ms easeOutCubic`；严格遵循 `MediaQuery.disableAnimations`（关闭动画时脉冲点退化为静态高亮实心圆）；所有语义状态必须同时具备「颜色 + 文案/图标」双重编码 | `ThudoPulseDot`、进度动画、编辑态交互 |

### 1.2 12 个共享视觉原语规范

| # | 原语名称 | 职责与核心 API / 形态 | 替换/覆盖场景 |
| :-: | :--- | :--- | :--- |
| 1 | **`ThudoStatusPill`** | 统一状态胶囊：`tone`（6 语义色）、`size`（`xs`/`sm`）、可选前置 `icon` 或 `ThudoPulseDot`、可选 `onTap`。 | 新鲜度徽章、紧急度/逾期、低额 `预警`、`考试`、`重要`、`网页版`、`原生`、THOS 节点状态。 |
| 2 | **`ThudoArcGauge`** | 220° 半圆弧形仪表盘：`value`、`max`、分段阈值色、中心 Tabular 主数值 + 副标签。 | 教务 GPA 仪表盘、Glance 教务微缩版、体育信用分扩展视图。 |
| 3 | **`ThudoProgressRing`** | 圆形进度环：`progress`（0–1）、`diameter`（28–68px）、`strokeWidth`、中心紧凑文字或分数。 | 学期进度、图书馆馆情空座率、体育信用分环（100 分制）、体测总分、洗衣机可用率。 |
| 4 | **`ThudoSegmentedBar`** | 多段水平比例条：`List<BarSegment>(ratio, color, label)`、`height`（4–8px）、圆角端点、可选下方紧凑图例。 | 替代单一 `_GlanceMicroBar`；用于洗衣机（空闲/使用中/故障）、教务成绩分档、培养方案学分、财务实发/扣税比、三源待办占比。 |
| 5 | **`ThudoTearOffDateBadge`** | 拟物撕页日历徽标：`monthLabel`（语义色顶栏）、`dayNumber`（粗体 Tabular 数字）、可选 `weekday` 或 `D-N` 角标。 | 教务考试卡、校内活动日程卡、信息门户倒计时卡、首页考试课程高亮。 |
| 6 | **`ThudoMiniSparkline`** | 轻量 `CustomPainter` 折线趋势图：`points`、主色描边、底部 12% 透明度渐变填充、末点高亮圆点；数据不足 2 点时自动退化为基准横线。 | 校园卡近 7 笔余额走势、宿舍电费日耗趋势、TUNet 流量走势。 |
| 7 | **`ThudoDotMatrix`** | 紧凑状态点阵：`items`（支持 `active`/`partial`/`empty`/`alert` 4 态）、单行或小网格排列。 | 课表 7 天课程密度、网络学堂在修课程点、空闲教室教学楼余量密度、网络自助在线终端点数。 |
| 8 | **`ThudoPulseDot`** | 实时脉冲状态点：`color`、`size`（6–8px）、`animate`（尊重减少动态效果设置）。 | 「正在上课」「进行中」「在线」「15m 实时」及站内信/公告未读提示。 |
| 9 | **`ThudoEmptyStateCard`** | 标准化空态卡：淡色圆形图标底座 + 标题 + 单行说明 + 可选主/次动作胶囊（CTA）。 | 今日已完课/无课、无待办、洗衣机未绑定宿舍楼（`去绑定宿舍楼 →`）、学堂无新动态。 |
| 10 | **`ThudoErrorStateCard`** | 标准化异常/离线/重登卡：语义警示左竖条 + 明确原因 + 缓存态标注 + 一键 `重试` / `重新登录` 按钮，支持卡片内局部嵌入。 | 首页各模块独立报错、待办卡学堂/THOS 互不遮盖的独立报错条、Glance 单卡同步失败。 |
| 11 | **`ThudoSurface.leadingAccentColor`** | 为 `ThudoSurface` 增加可选 `Color? leadingAccentColor` 与 `double leadingAccentWidth = 3.5`，由容器内部统一裁切圆角绘制左侧语义色条。 | 彻底消除课表、待办、公告、财务、THOS 中手写 `IntrinsicHeight` 嵌套带来的布局开销与圆角错位。 |
| 12 | **`GlanceVisualSpec`** | 强类型微可视化声明模型（Dart `sealed class`）：`MetricSparklineSpec`、`ArcGaugeSpec`、`ProgressRingSpec`、`SegmentedBarSpec`、`DotMatrixSpec`、`HeadlineTickerSpec`、`StatusPulseSpec`、`EventDateSpec`、`ActionRequiredSpec`。 | 驱动全部 16 张服务 Glance 卡片按数据语义渲染专属微图，告别「千卡一面」的单一进度条。 |

---

## 二、App 首页「概览」卡片升级（Before → After）

对应代码：`lib/features/overview/overview_page.dart`、`widgets/overview_hero_card.dart`、`today_courses_card.dart`、`campus_todo_card.dart`、`campus_services_section.dart`。

| 模块 | Before（现状痛点） | After（视觉与结构升级） |
| :--- | :--- | :--- |
| **顶部页头** (`_OverviewHeader`) | 标题、新鲜度徽章、问候语、日期、教学周药丸与右侧 4 个按钮横向拥挤；离线提示条与正文视觉割裂。 | **双层呼吸布局**：左主栏保留大标题 + `ThudoPulseDot` 融合新鲜度状态；副栏合并「问候语 · M月d日 星期X」与紧凑教学周进度药丸（内嵌迷你进度底轨 `第 X/Y 周`）。右侧收敛为「数据健康状态点 + 刷新 + 编辑概览 + `...`」统一图标按钮组。离线/过期提示条改为柔和琥珀色可折叠 `ThudoSurface` 顶栏。 |
| **焦点双槽 Hero 卡** (`OverviewHeroCard`) | 宽屏（`>=600px`）双槽并排、窄屏堆叠，但两槽均为纯文字排版，缺少「正在上课」动态感与「逾期红警」视觉锚点。 | **双槽语义强化**：<br>• **槽位 1 · 下一节课程**：接入 `ThudoSurface.leadingAccentColor`（课程色/考试红）；「进行中」状态叠加 `ThudoPulseDot` + 右上 Tabular 倒计时胶囊，卡片底部增加 3px 实时下课进度条。<br>• **槽位 2 · 近期焦点待办**：左竖条随紧急度着色（6h 红 / 24h 琥珀 / 常规紫）；标题右侧强化 Tabular 倒计时芯片，存在逾期项时以独立高对比红色 `ThudoStatusPill`（`已过期 M`）并列提示，附带来源微标（`作业`/`办事`/`自定义`）。 |
| **今日课程卡** (`TodayCoursesCard`) | 普通列表展示起止时间与课名，进行中仅靠纯文字标识；考试卡片与普通课程区分度依赖小药丸。 | **轻时间轴课程流**：每行采用 `ThudoSurface.leadingAccentColor`；当前进行中课程高亮淡紫底色 + `ThudoPulseDot` + 实时已上进度遮罩；考试行左侧切换为迷你 `ThudoTearOffDateBadge` 或红色 `考试` `ThudoStatusPill`，清晰突出 `考场 · 座位号 XX`。完课/无课/报错分别接入 `ThudoEmptyStateCard` 与 `ThudoErrorStateCard`。 |
| **待办事项卡** (`CampusTodoCard`) | 4 来源筛选药丸 + 新建按钮 + 纯文本汇总行 + 三源最多 15 条混排，视觉层次偏平、紧急项扫描慢。 | **占比可视化 + 紧急度分层**：汇总行下方增加 4px 三源占比 `ThudoSegmentedBar`（学堂紫 / THOS 蓝 / 自定义青）与独立红色 `已过期 N` 胶囊；列表项按来源与紧急度应用 `ThudoSurface.leadingAccentColor`，3 天内倒计时统一为 Tabular `ThudoStatusPill`；自定义待办保留原地勾选（带平滑删除线）与撤销删除；学堂与 THOS 报错继续通过独立内嵌 `ThudoErrorStateCard` 互不遮盖。 |
| **校园服务区块** (`CampusServicesSection`) | 默认固定 6 张卡片与服务大厅共用同一模板，均是「大号字 + 3.5px 细条 + 2 行说明」，信息形态同质化。 | **Glance 微图同步升级**：直接复用第三章 `GlanceVisualSpec` 渲染；低电费/低余额卡片自动启用淡红警告底色与红色 `预警` `ThudoStatusPill`；编辑态下卡片显示柔和虚线描边、置顶排序/移除角标，末尾「添加服务卡片」升级为 L3 Ghost Card 虚线槽位。 |

---

## 三、服务大厅与 16 张 Glance 卡片重构

对应代码：`lib/features/services/service_catalog_page.dart`、`peer_service_registry.dart`、`widgets/service_card.dart`、`widgets/extra_services_glance_card.dart`、`lib/features/overview/widgets/service_glance_preview.dart`。

### 3.1 全部 16 张 Glance 卡片类型化微可视化矩阵

每张 Glance 卡片统一保留顶栏（分类色图标 + 标题 + 精简状态点/时间戳 + 单卡刷新按钮），主体由 `GlanceVisualSpec` 驱动专属微图；关闭预加载统一显示轻量引导态，离线态保留缓存数据并标注 `缓存 HH:mm` 胶囊。

| # | 服务名称（ID） | 分组 | `GlanceVisualSpec` 类型 | 表面直显结构与视觉重点 | 阈值预警 / 特殊态规则 |
| :-: | :--- | :--- | :--- | :--- | :--- |
| 1 | **网络学堂** (`learn`) | 核心 | `DotMatrixSpec` | 主指标 `{N} 门在修` + 课程彩色 `ThudoDotMatrix` + 前 2 门课名芯片 | 无课态切换为紧凑空态说明 |
| 2 | **教务** (`registrar`) | 核心 | `ArcGaugeSpec` | 右侧迷你 `ThudoArcGauge`（4.0 满分弧）+ 左侧 `GPA X.XX` 与 `{N} 门` + 考试场次胶囊 | 无 GPA 时自动降级为 `{N} 门课程成绩` |
| 3 | **校园资讯** (`info`) | 核心 | `HeadlineTickerSpec` | `ThudoPulseDot` 最新标识 + 1 号头条（加粗）+ 2 号副头条（次要色，左细线引导） | 无更新时显示上次同步时间 |
| 4 | **图书馆** (`library`) | 核心 | `SegmentedBarSpec` | `在馆 {N} 人` + 场馆占用率 `ThudoSegmentedBar` + 前 2 个场馆名 | 仅返回场馆数时隐藏在馆人数 |
| 5 | **校园卡** (`campus_card`) | 核心 | `MetricSparklineSpec` | 大号 Tabular `¥XX.XX` + 近几笔余额 `ThudoMiniSparkline` + 余额标签 | `< ¥20` 触发绯红数字 + `预警` 胶囊 + 红色折线 |
| 6 | **空闲教室** (`classroom`) | 核心 | `DotMatrixSpec` | `{N} 栋教学楼` + 教学楼空闲度 `ThudoDotMatrix` + 前 3 栋楼名胶囊 | 无空闲楼栋时显示柔和灰态 |
| 7 | **宿舍电费** (`electricity`) | 核心 | `MetricSparklineSpec` | 大号 Tabular `¥XX.XX` + 日耗/余量 `ThudoMiniSparkline` + 更新时间 | `< ¥20` 触发绯红数字 + `电费偏低` 胶囊 + 红色微图 |
| 8 | **网络自助** (`usereg`) | 核心 | `DotMatrixSpec` | 账户余额大号字 + 在线终端数量圆点阵（`ThudoDotMatrix`） | `< ¥10` 触发红色 `预警` 胶囊与告警色条 |
| 9 | **校园网** (`tunet`) | 核心 | `StatusPulseSpec` | `ThudoPulseDot`（在线绿/离线灰/异常红）+ 认证状态胶囊 + 简洁连接摘要 | 探测失败显示 `无法确认本机网络` 警告态 |
| 10 | **洗衣机** (`laundry`) | 对等 | `SegmentedBarSpec` | 超大号 `{idle} 台空闲` + 三段 `ThudoSegmentedBar`（空闲绿/使用中琥珀/故障灰）+ 楼名与 `3m 自动刷新` 标 | **未绑定楼栋**切换 `ActionRequiredSpec`：直接呈现 `去绑定宿舍楼 →` 行动胶囊；全忙变琥珀 |
| 11 | **办事待办** (`thos`) | 对等 | `StatusPulseSpec` | `{N} 项待办` + 状态 `ThudoStatusPill` + 首条待办标题 | 存在退回修改项时左竖条与胶囊同步标红；0 项显示翡翠绿 `暂无待办` |
| 12 | **图书馆馆情** (`extra_library_traffic`) | 对等 | `ProgressRingSpec` | 右侧 `ThudoProgressRing`（精确空座率）+ 左侧 `在馆 {N} 人` 与 `剩余 A / B` | SWR 公开缓存支持离线先显；饱和（`<10%`）变琥珀/红 |
| 13 | **清华云盘** (`extra_cloud`) | 对等 | `StatusPulseSpec` | `ThudoPulseDot` 服务正常灯 + `Seafile {version}` 胶囊 + 特性数说明 | 异常时切琥珀提示 |
| 14 | **新清华学堂** (`extra_hall`) | 对等 | `EventDateSpec` | 迷你日历角标 + `{N} 场近期演出` + 首场演出标题（最多 2 行） | 无演出显示柔和灰态文案 |
| 15 | **今日宣讲会** (`extra_career`) | 对等 | `EventDateSpec` | `ThudoPulseDot` 今日标识 + `今日 {N} 场` + 首场宣讲会标题 | 今日无场次切空态提示 |
| 16 | **校园班车** (`extra_bus`) | 对等 | `StatusPulseSpec` | `{N} 条线路` + `工作日 {时刻}` 时刻胶囊 + 校内班车副标 | 周末/节假日自动高亮对应班次标签 |

### 3.2 服务大厅 L0–L3 Bento 与 Ghost-Card 分层重设计

解决当前 98 张卡片（9 核心 + 24 对等 + 3 门户原生 + 62 WebView）视觉权重趋同、滚动疲劳的问题：

| 层级 | 对应内容（数量） | 布局形态与视觉规格 |
| :--- | :--- | :--- |
| **L0 · 实时 Bento 区** | 16 张支持 Glance 的服务卡片（9 核心 + 7 对等） | 响应式 Bento 网格（窄屏 2 列，宽屏 3–4 列；高关注项如校园卡/电费/洗衣机支持自适应高度），采用 L0 卡片表面 + 专属 `GlanceVisualSpec` 微图，成为服务大厅第一视觉焦点。 |
| **L1 · 原生功能快捷区** | 17 张对等纯静态快捷卡（体育 2 / 财务 3 / 学习 6 / 校园与图书馆 6） | 按领域分组展示紧凑双列/三列卡片：去除冗余 2 行长说明（收紧为 1 行核心价值），右侧统一极简动作胶囊或细箭头，降低高度约 25%。 |
| **L2 · 信息门户增强区** | 3 张原生增强入口卡（工作台与消息 / 活动日程 / 应用导航与通讯录） | 独立分区标题 + `原生` `ThudoStatusPill`；采用 L2 淡底色横向特征卡，附带清晰图标底座与核心能力标签，与下方 WebView 明确区隔。 |
| **L3 · 免登录 WebView Ghost-Card 目录** | 62 张信息门户免登录直达卡（4 分组：教务 18 / 财务 11 / 生活 17 / 网信 16） | **Ghost-Card 轻量化目录**：默认提供 4 分组筛选标签（或可折叠分组），卡片改为 1px 发丝边框、透明/极淡底色的单行紧凑芯片布局（分组色小图标 + 标题 + 6 项原生重复入口标注 `网页版` 灰胶囊 + 外链微图标），大幅缩短页面总滚动高度并清晰传达「外部网页直达」预期。 |

### 3.3 独立聚合概况组件（`ExtraServicesGlanceCard`）2×2 重设计

将 `lib/features/services/widgets/extra_services_glance_card.dart` 现有的 4 枚单行胶囊升级为 **2×2 Bento 四象限概况卡**：
- **统一顶栏**：标题「校园实时概况」+ SWR 最近同步时间戳 + 单键手动刷新按钮。
- **2×2 四象限网格**（每格独立可点击直达对应详情页）：
  1. **左上 · 图书馆馆情**：迷你 `ThudoProgressRing` + 在馆人数与剩余座位数。
  2. **右上 · 新清华学堂**：演出场次 Tabular 大号字 + 下一场演出截断标题。
  3. **左下 · 今日宣讲会**：`ThudoPulseDot` + 今日场次 + 首场企业/标题预览。
  4. **右下 · 校园班车**：线路数 + 工作日/当前时段时刻胶囊。

---

## 四、10 个原生桌面小组件与小组件中心升级

对应代码：`lib/features/widgets/`、`android/app/src/main/kotlin/io/github/canxin121/thudo/widget/`、`android/app/src/main/res/layout/widget_thudo_*.xml`、`ios/ThudoWidgets/*.swift`、`macos/ThudoWidgets/*.swift`。

### 4.1 10 个原生小组件图形化升级清单（Apple & Android）

全系继承 `ThudoWidgetConfig`（5 主题 / 5 强调色 / 3 密度 / 3 背景透明度 / 隐私脱敏 `hideSensitiveAmounts`），以下为各组件的图形化增量升级：

| # | 小组件（ID） | Apple（SwiftUI WidgetKit + 锁屏）升级 | Android（RemoteViews + Canvas Bitmap）升级 |
| :-: | :--- | :--- | :--- |
| 1 | **今日校园** (`overview`) | Medium/Large 左侧课程卡加入实时进度条与脉冲状态点；Large 底部状态条升级为迷你图标 + 阈值着色芯片。 | 顶部周次与同步时间排版对齐；焦点课程与 DDL 间增加语义色左竖条，`<175dp` 紧凑态平滑隐藏次要副标题。 |
| 2 | **今日课表** (`schedule`) | 课程进行中叠加时间进度填充底色；Medium 右侧后续课程增加左侧细时间轴连接线；锁屏 `Rect` 强化 Tabular 倒计时。 | 焦点课卡通过 Bitmap 绘制迷你下课进度条；后续课程色点与时间严格等宽对齐。 |
| 3 | **待办与 DDL** (`todos`) | 紧急度色条升级为圆角语义竖条；Large 顶部主卡展示倒计时胶囊 + 紧迫度渐变微底；锁屏 `Circular` 改用 `Gauge` 环表示紧迫度。 | 列表项统一左侧紧急色条与右侧高对比倒计时胶囊；紧凑态（2 条）防止标题与时间重叠截断。 |
| 4 | **校园状态** (`campusStatus`) | 2 张 KPI 主卡内嵌迷你微图（电费/一卡通阈值条、图书馆占用条）；图书馆预约横幅加入签到倒计时胶囊。 | 通过 Canvas Bitmap 为电费/一卡通/流量 KPI 卡补齐阈值进度条；紧凑态单行条保留低额红点预警。 |
| 5 | **考试倒计时** (`exam`) | Small/Medium 主卡融入迷你拟物撕页日历徽标（`M月/d日`）+ `D-N` 渐变紧急胶囊；`≤1天` 绯红高亮。 | 顶部主卡接入撕页日期块布局与 Tabular `D-N` 徽章，与 App 内教务考试卡保持视觉一致。 |
| 6 | **学期进度** (`termProgress`) | 优化 62pt 进度环渐变描边与端帽圆角，环内 `W/总周` 字号层次微调；离线 7 天零点演进保持不变。 | **核心视觉补齐**：用 Canvas Bitmap 绘制圆形进度环替换旧横向条，实现与 Apple 端一致的环形视觉语言。 |
| 7 | **宿舍洗衣机** (`laundry`) | Small/Medium 增加三段可用率比例条（空闲/使用中/故障）；超过 15m TTL 顶部浮现醒目琥珀过期刷新条（对齐 Android）。 | 通过 Canvas Bitmap 绘制双卡可用率进度条；保留超 15m 顶部点击刷新警告条并优化紧凑态单行汇总可读性。 |
| 8 | **TUNet 校园网** (`tunet`) | Small/Medium 流量进度升级为分段阈值弧/条（免费额度内绿、超额橙红），`hideSensitiveAmounts` 开启时保持排版不塌陷。 | 通过 Canvas Bitmap 绘制流量额度进度环/条，清晰展示已用 GB、免费额度占比与在线设备状态。 |
| 9 | **网络学堂新动态** (`learnUpdates`) | 类型标签升级为彩色微图标胶囊（作业/课件/成绩/讨论/公告），未读项前置蓝色脉冲点，提升多条扫描效率。 | 补齐 5 类动态的独立着色左竖条与紧凑相对时间戳，空态展示居中图标 + 柔和双行文案。 |
| 10 | **校园快捷启动** (`quickLaunch`) | 统一 2×2 / 4×1 图标容器圆角与柔和分类渐变底色，增强桌面图标辨识度与点击热区反馈。 | 4×1 / 2×1 按钮统一圆角波纹与分类底色，修复极端缩放比例下文字裁切。 |

### 4.2 Android Canvas Bitmap 视觉对齐架构

针对 Android `RemoteViews` 原生不支持自定义矢量环、多段圆角条及微折线的限制，引入轻量 **`ThudoWidgetCanvasRenderer`**：
1. **渲染范围**：仅用于 4 类微图——`ProgressRing`（学期进度 / 图书馆馆情）、`SegmentedBar`（洗衣机可用率）、`ThresholdBar/Arc`（TUNet 流量 / 电费余额）、`MiniProgress`（课表进行中进度）。文本、点击热区与容器骨架仍保留原生 `RemoteViews`，确保系统字体缩放与 TalkBack 无障碍完好。
2. **主题与 DPI 适配**：根据 `AppWidgetManager` 当前尺寸与 `displayMetrics.density` 生成 `2x–3x` 清晰度 `ARGB_8888` Bitmap，直接读取 `ThudoWidgetConfig` 的主题色与深浅色 Token。
3. **内存与 IPC 防护**：单张微图尺寸严格限制在 `<= 240×240 px`（`< 230 KB`），单次 `RemoteViews` 总载荷控制在 `< 500 KB`，杜绝 `TransactionTooLargeException`；若 OOM 或渲染异常，自动回退至 XML 原生 `ProgressBar`。

### 4.3 应用内「小组件中心」Widget Studio 壁纸预览升级

在 `lib/features/widgets/` 现有快照预览基础上升级为 **Widget Studio**：
- **真实壁纸预览舞台**：提供 4 套模拟桌面壁纸底图（浅色磨砂 / 深色极光 / 清华紫渐变 / 高对比纯色），支持实时切换尺寸规格（Apple `Small`/`Medium`/`Large`/`Lock Screen` 与 Android `4×2`/`2×2`/`4×1` 紧凑态）。
- **所见即所得配置面板**：将 `ThudoWidgetConfig` 全部开关（5 主题、5 强调色、3 密度、3 透明度、`hideSensitiveAmounts`、`showCourseLocation`、`showTomorrowPreview`、`showSyncTimestamp`、`showRefreshButton`）与预览舞台毫秒级联动。
- **平台引导闭环**：Android 直接透出「一键固定到桌面（`requestPinWidget`）」与后台保鲜状态诊断；iOS/macOS 提供对应尺寸添加指引；Windows/Linux/Web 保持桌面快照看板与手动刷新能力。

### 4.4 4 项 P0 + P1 缺陷修复清单（✅ 已全部修复，见 `c33290b`）

> 额外同步修复：Apple 刷新 Deep Link 参数统一为 `?scope=`、`QuickLaunch` Small 形态单链接约束与 SF Symbol 安全校验、`formattedElectricity(hideSensitive:)` 脱敏、Android `TermProgress` 离线本地演进及未登录态 `scrubForSignedOut()`。

| 优先级 | 缺陷项 | 影响范围 | 根因与现状 | 修复方案与验收标准 |
| :-: | :--- | :--- | :--- | :--- |
| **P0** | **考试小组件 Deep Link 单复数不一致** | Apple `ThudoExamWidget` → Flutter 路由 | 如清单 1.2 所记，Apple 端跳转 URL 误写为 `target=exams`，与 App 路由约定的 `target=exam` 不匹配，导致点击无法精准直达教务考试页。 | 统一 Apple SwiftUI 端 Deep Link 为 `target=exam`（同时在 Flutter 路由解析层兼容 `exams` 别名作为防呆兜底）；验证 iOS/macOS 主屏与锁屏点击均直达考试页。 |
| **P0** | **隐私脱敏与过期鉴权态跨组件一致性** | 全端 `overview` / `campusStatus` / `tunet` | 开启 `hideSensitiveAmounts` 或登录态失效时，部分小组件缓存快照可能短暂残留明文金额，或与未登录引导卡的判定边界不一致。 | 在快照序列化层与原生渲染层实施双重脱敏（明文替换为 `¥•••` 但保留低额预警胶囊）；登录失效时除 `quickLaunch` 与离线 `termProgress` 外，统一切换为脱敏登录引导卡。 |
| **P1** | **学期进度小组件跨端点击落点不统一** | Android vs. Apple `termProgress` | 清单 1.2 显示 Android 点击跳转「校历」，Apple 点击跳转「课表」，双端心智割裂。 | 统一双端默认 Deep Link 指向「学期课表（附带校历周次视图）」或在 `ThudoWidgetConfig` 中保持一致目标路由，并在 Widget Studio 标注点击去向。 |
| **P1** | **洗衣机 15 分钟短 TTL 过期提示与刷新对齐** | Apple `ThudoLaundryWidget` & Android 紧凑态 | 洗衣机严格 15m TTL；Android 已有顶部可点击刷新的过期警告条，Apple 端与 Android 紧凑态（`<175dp`）缺少对等的醒目过期提示与一键刷新触发。 | Apple 端在超过 15m 后顶栏展示琥珀色过期胶囊并绑定 iOS 17+/macOS 14+ `AppIntents` 原地刷新；Android 紧凑态保留精简过期图标与点击刷新广播。 |

---

## 五、7 个高频二级功能页视觉升级

对应清单第四章，优先对信息密度最高、视觉提升收益最大的 **7 个功能模块** 实施结构化升级：

| # | 功能页面（文件路径） | 现状痛点 | 核心视觉升级方案 |
| :-: | :--- | :--- | :--- |
| 1 | **网上服务大厅 THOS**<br>`lib/features/thos/*.dart` | 待办与我的事项折叠卡依赖纯文本与单条进度条，退回修改项警示不够强，服务目录卡层次偏平。 | • 接入 `ThudoSurface.leadingAccentColor`（退回标红、待处理琥珀、已办结翡翠绿）与 `ThudoStatusPill`。<br>• 折叠展开区将单条进度条升级为 **多节点水平/纵向步骤条（Stepper）**，清晰标出已完成、当前停滞与驳回节点，保留一键 `免登录网页办理` CTA。<br>• 服务目录卡增加在线可办 `ThudoPulseDot` 状态点与紧凑部门标签。 |
| 2 | **体育场馆预约**<br>`lib/features/sports/sports_page.dart` | 时段列表逐条纵向平铺，难以横向对比「不同场地 × 不同时段」余量；100 分信用分藏在折叠卡内不易察觉。 | • **Venue × Slot 余量矩阵**：新增「场地 × 时段」紧凑热力矩阵视图（翡翠绿可约 / 浅灰已满 / 琥珀已选，支持点击单元格直出预约确认底栏），同时保留列表视图切换。<br>• **信用分环外显（Credit Ring）**：将 100 分制 `ThudoProgressRing` 提升至顶部摘要卡右侧常驻展示（点击展开扣分明细），搭配场馆余量 `ThudoSegmentedBar` 与已绑定电话胶囊。 |
| 3 | **财务与补助**<br>`lib/features/finance/finance_page.dart` | 研究生补助、银行缴费、电子发票三大页签仅有 3 指标纯数字卡 + 流水长列表，缺乏月度波动与税后到手比例直观感知。 | • **月度堆叠柱状图（Monthly Stacked Bar）**：在补助与银行缴费顶栏新增轻量 `CustomPainter` 近 6/12 个月堆叠柱图（区分实发与扣税/不同来源），支持点击月份联动筛选下方明细。<br>• **到手比例条（Take-Home Ratio）**：3 指标卡下方嵌入 `ThudoSegmentedBar` 直观展示「实发占比 vs. 扣税占比」。<br>• 流水与发票卡统一 `ThudoSurface.leadingAccentColor`、右对齐 Tabular 金额，电子发票保留 `可报销`/`红字票据` `ThudoStatusPill` 及高辨识度 `下载 PDF` / `浏览器查看` 双按钮。 |
| 4 | **校内活动日程**<br>`lib/features/info_portal/info_events_page.dart` | 活动卡片以纯文本罗列时间、地点、主讲与标签，日期辨识度弱，长列表浏览疲劳。 | • **撕页日历卡片化**：每张活动日程卡左侧引入 `ThudoTearOffDateBadge`（月/日 + 星期），视觉锚定活动日期。<br>• 主体区重组为「分类 `ThudoStatusPill` + 标题 + 原地点赞/收藏按钮」顶行，下方为带微图标的「时间 · 地点 · 主讲」元数据行及 `#标签` 轻芯片行。<br>• 顶部搜索筛选卡增加「今天 / 本周 / 讲座 / 演出」快捷芯片。 |
| 5 | **信息门户工作台**<br>`lib/features/info_portal/info_workbench_page.dart` | 校历摘要、跨系统待办分组、倒计时、站内消息与常用应用视觉元素混杂，部门与系统归属感弱。 | • **倒计时卡升级**：统一接入 `ThudoTearOffDateBadge` + 紧迫度 `ThudoStatusPill`（`今天截止` 红 / `≤3天` 琥珀 / 常规蓝）。<br>• **部门与系统单字头像（Avatars）**：为跨系统待办分组卡、收藏部门条、站内消息卡引入柔和色块单字/双字 Monogram Avatar，站内未读消息叠加 `ThudoPulseDot`。<br>• 官方校历摘要卡底部的 3 项指标升级为等宽可点击 KPI 槽位，直接锚点滚动至对应区块。 |
| 6 | **网络学堂公告**<br>`lib/features/learn_announcements/learn_announcements_page.dart` | 重要公告与未读公告主要靠图标和小字区分，附件名混在正文元数据中不直观。 | • **语义左竖条（Accent Bar）**：接入 `ThudoSurface.leadingAccentColor`（重要公告清华紫/琥珀、未读钴蓝、已读隐去），未读项标题前置 `ThudoPulseDot`。<br>• **独立附件条（File Attachment Strip）**：含附件的公告底部独立渲染横向可滚动附件芯片条（按 PDF/PPT/ZIP/DOC 自动匹配文件图标 + 截断文件名 + 一键预览/下载指示），与发布者/日期元数据解耦。 |
| 7 | **校医院药品与校园黄页**<br>`lib/features/public_campus/hospital_medicine_page.dart`<br>`phonebook_page.dart` | 属于早期页面，仍存在旧样式卡片与零散间距，价格/收费类别/一键复制电话的视觉层级偏弱。 | • **Forui 体系对齐**：全面迁移至 `ThudoSurface` 与统一 `ThudoStatusPill`。<br>• **校医院页**：顶部挂号预约与公费医疗报销升级为高对比双快捷大卡；药品卡右上角以 Tabular 粗体高亮 `¥单价/单位`，报销/收费类别改用语义胶囊，规格/单位/产地以紧凑双列键值对排版。<br>• **校园黄页页**：强化上级单位面包屑层级；电话号码升级为高可点性一键复制 `ThudoStatusPill`（带电话图标与复制成功轻反馈），办公地点与办理事项分行清晰呈现。 |

---

## 六、分阶段实施路线与验收清单

### 6.1 推荐实施波次

| 阶段 | 核心交付 | 状态 / Commit |
| :--- | :--- | :--- |
| **Phase 1 · 视觉底座** | 落地共享原语（`lib/core/widgets/thudo_visual_primitives.dart`）与 Token 收敛；完成 `ThudoSurface.leadingAccentColor` 与 `GlanceVisualSpec` 建模。 | ✅ 已合入 `main`（`5d3916e`） |
| **Phase 2 · 首页与服务大厅** | 升级首页概览 6 文件 + 16 张 Glance 微图 + 服务大厅 L0–L3 Bento/Ghost-Card + 2×2 `ExtraServicesGlanceCard`。 | ✅ 已合入 `main`（`e9464fe`、`e02be82`） |
| **Phase 3 · 原生小组件与 Bug 清零** | 合入 4 项 P0/P1 修复 + 额外跨端修复；落地 Android `ThudoWidgetCanvasRenderer.kt` 与 Apple SwiftUI 图形化升级（iOS/macOS 100% 字节一致）；上线 Widget Studio 壁纸预览。 | ✅ 已合入 `main`（`c33290b`） |
| **Phase 4 · 7 大高频功能页** | THOS、体育（矩阵+信用环）、财务（柱图+到手比）、学堂公告、活动日程、信息门户工作台、校医院与校园黄页已全部合入 `main`。 | ✅ 已合入 `main`（`82240af`、`e0fa876`、`d44c361`） |
| **Phase 5 · 二期全量长尾页补齐（13 文件）** | 网络学堂 4 弹窗（作业/课件/讨论/日历）+ 校历、教务读页（考试/成绩/课表）+ 雨课堂、学业扩展 5 子页（59 卡）+ 校园生活扩展 3 子页（46 卡）、P2 校园服务（邮箱/就业/云盘/大礼堂）+ 办事指南、信息门户目录与电子馆藏已全部合入 `main`。 | ✅ 已合入 `main`（`d5d3518`、`e8f8ff9`、`f972576`、`86b23ee`、`ddb6a55`） |
| **Phase 6 · 三期全库收官（20 文件）** | 补齐 `471cb8b` 新资讯页与 6 个新增弹窗/区块、THOS 剩余 2 页、高风险直达中心与校园黄页、选课/借阅弹窗与通用服务详情兜底页、主服务工作区内嵌子卡、概览二级目标页、服务目录静态卡域色徽章，以及账号/云同步/应用更新弹窗。 | ✅ 已合入 `main`（`57b019d`、`1bf1740`、`c3f301d`、`939719a`、`e86e972`） |

### 6.2 视觉与工程验收门禁

- **双色主题与对比度**：浅色、深色及清华紫强调色下，所有 `ThudoStatusPill`、微图与 Ghost-Card 文本对比度满足 WCAG AA（`>= 4.5:1`）。
- **响应式断点**：验证窄屏（`360px`）、折叠/平板（`>= 600px` Hero 并排、`>= 680px` 课表待办并排）及桌面宽屏无溢出、无截断错位；Android 小组件 `< 175dp` 紧凑态与 `RemoteViews` Bitmap 体积 `< 500 KB` 均通过实机验证。
- **数字与状态一致性**：所有 KPI、金额、倒计时启用 Tabular Figures；`hideSensitiveAmounts` 隐私脱敏、离线缓存标注、学堂/THOS 独立报错隔离及 15 分钟洗衣机过期提示均无功能回退。
- **无障碍与减少动效**：开启系统「减少动态效果」时 `ThudoPulseDot` 停止闪烁；原生小组件与 App 卡片语义标签（Semantics / ContentDescription）完整可读。


### 6.3 落地验证记录（2026-12-14）

- **静态分析**：`flutter analyze lib/` 全量通过（`No issues found!`）。
- **回归测试**：
  - `test/widget_snapshot_test.dart`：10/10 通过
  - 概览页相关测试：46/46 通过（含 `ThudoPulseDot` 在测试绑定下的静态光晕兼容处理）
  - 服务大厅测试（`service_catalog_page_test.dart`、`service_catalog_repository_page_test.dart`）：5/5 通过
  - THOS 待办测试：7/7 通过
  - 校园黄页、校医院、电子馆藏与 WebView 直达中心测试（`test/public_campus/`）：全部通过
  - 二期/三期全量回归（`learn_homework`、`learn_files`、`learn_discussions`、`learn_term_calendar`、`school_calendar`、`thukit_academic_extra`、`thukit_campus_life_extra`、`wave1_campus_life_ux`、`wave2_yuketang_and_2fa`、`wave3b_downloads_and_yuketang`、`wave2_p3_campus_views`、`thukit_news`、`info_portal_wiring_upgrade`、`thos_services`、`service_catalog`）：核心测试套件 **47/47 全部通过**
- **跨端一致性**：`ios/ThudoWidgets/*.swift` 与 `macos/ThudoWidgets/*.swift` 校验 100% 字节一致。
