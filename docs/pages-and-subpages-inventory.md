# THUdo 全量页面、子页面与排版布局清册

> 代码基线：`origin/main`（已同步第三轮信息架构扁平化/暗色高密度重构 `1470006`..`0c2f5a0` 及第四轮全站等宽满行布局均衡改造）  
> 关联文档：[卡片与桌面组件清册](./cards-and-widgets-inventory.md) · [ThuKit 新能力集成与 WebView 安全边界](./thukit-sdk-and-webview-boundary.md) · [视觉优化实施计划](./cards-visual-optimization-plan.md)

本文档完整梳理 THUdo 客户端的所有界面层级，涵盖 **认证引导流、顶层 5 Tab 主壳、概览卡片点击目标页、单级扁平服务中心目录、9 大核心工作台、独立校园业务页、二级/三级模态弹窗、以及免登录安全 WebView 容器**。每个条目均说明：**源码位置与类名、进入入口与下游跳转、展示内容与字段、排版布局与响应式断点**。

---

## 全景导航与数量总览

```text
ThudoApp (lib/app.dart)
├── 认证与引导状态机
│   ├── LoginPage (统一身份认证)
│   ├── SecondFactorPage (短信 / TOTP / 微信 2FA)
│   ├── UseregLoginPage (校园网自助登录)
│   └── DormitoryOnboardingPage (首次宿舍绑定)
└── ThudoAppShell / OverviewPage (5 顶层 Tab，IndexedStack 懒加载)
    ├── Tab 0 概览 ── Hero 双栏卡 + 16 张实时速览卡 + 全局状态/定制/待办弹窗
    ├── Tab 1 课表 ── SemesterSchedulePage (14 节次网格 + 顶栏校历/学期时间线入口 + 9 个子弹窗/编辑器)
    ├── Tab 2 课程 ── 网络学堂单页工作台 (宽屏 >=920px Master-Detail 双栏内联作业/公告/资料/讨论，零冗余顶栏 Tab)
    ├── Tab 3 服务 ── ServiceCatalogPage (单级唯一分类筛选 + 零分区标题统一高密度流式网格)
    │                  ├── 9 大核心服务工作台 (ServiceWorkspacePage，全宽无冗余二级 Tab)
    │                  ├── 24+ 独立原生业务页 (洗衣机/雨课堂/体育/财务/学业/生活/THOS/门户/公共校园)
    │                  └── 去重后的 51 项信息门户直达 + 26 项标准高危/审批 WebView-Only 流程 (CampusWebViewHubPage / AuthenticatedWebViewPage)
    └── Tab 4 设置 ── SettingsPage (4 张设置卡 + 桌面组件工坊 + 应用更新弹窗)
```

| 模块 | 页面 / 主视图数 | 二级子页 / Tab / 弹窗数 | 核心布局特征 |
| --- | :---: | :---: | --- |
| 认证流、主壳、概览与设置 | 8 | 15+（含 6 全局服务弹窗） | 3 档响应式导航（侧栏 / 窄轨 / 底栏）+ Hero 双栏 + 卡片网格 |
| 课表、校历与网络学堂套件 | 2 | 14+（含 9 课表弹窗 + 4 内联/模态学堂面板 + 校历/学期） | 14 节次时间轴矩阵 + 宽屏 Master-Detail 单页课程工作台 |
| 服务中心、9 核心工作台与洗衣机 | 4 | 15+（含 9 工作台 + 详情 + 同步） | 单级唯一分类 + 零分区标题高密度 4 列网格 + 全宽工作台 |
| 扩展校园服务、雨课堂与 P2 视图 | 2 | 13+（7 公共页含校园扩展查询 + 招聘分类 + 邮箱/云盘/选课/水木） | Split-Pane 分栏（雨课堂）+ SWR 缓存直读 + 列表/详情切换 |
| 教务、学业扩展与校园生活扩展 | 9 | 16+（含 6 Tab 学业扩展 / 5 Tab 校园生活扩展 / 成绩考试评教研读间弹窗） | GPA 弧形表 + 撕页日历 + 分段进度条 + 隐私门控证件照 + 响应式卡片网格 |
| 体育预约、财务中心与 THOS | 8 | 6+（含 4 Tab 财务中心 / 7 项 BankClient 只读查询 / 时段矩阵/信用/发票详情） | 矩阵/列表双视图 + 月度堆叠柱图 + 卡号脱敏只读财务 + 可折叠进度列表 |
| 信息门户增强页、公共服务与 WebView | 11 | 12+（含 AI 翻译/周视图/按日按月收藏/院系子站/订阅/目录/数据库弹窗） | 信息门户 6 原生页 + 26 项高危 WebView Hub + 面包屑下钻 + 统一会话注入 WebView |

---

## 一、认证流、主壳、概览与设置

### 1.1 认证与首次引导流（`lib/app.dart` 状态机驱动）

| 页面 | 路径与类名 | 入口与下游跳转 | 展示内容 | 排版与响应式布局 |
| --- | --- | --- | --- | --- |
| **统一身份登录页** | `lib/features/auth/login_page.dart`<br>`LoginPage` | 未登录默认落地页；成功后进入 `SecondFactorPage`、`UseregLoginPage`、`DormitoryOnboardingPage` 或主壳 | 品牌头、学号/密码输入、记住密码/协议提示、错误 `ThudoAlertBanner`、提交加载态 | 单列居中卡片，`maxWidth: 460`，`< 600px` 切换紧凑间距（`compact`） |
| **二次验证页** | `lib/features/auth/second_factor_page.dart`<br>`SecondFactorPage` | 统一认证触发 2FA 时进入；验证通过回到主状态机 | 短信验证码（含 60s 倒计时）、TOTP 动态口令、微信扫码/确认切换、重发与返回按钮 | 居中表单卡片，模式切换栏 + 验证码输入框 + 主按钮 |
| **网络自助登录页** | `lib/features/auth/usereg_login_page.dart`<br>`UseregLoginPage` | 状态机 `needsNetworkLogin` 或设置页/服务页触发 | 校园网账号/密码、图形验证码图片（点击刷新 `ThudoTappable`）、提交态 | `ServiceFeatureFrame` 包装的单列居中表单 |
| **首次宿舍绑定页** | `lib/features/auth/dormitory_onboarding_page.dart`<br>`DormitoryOnboardingPage` | 首次登录且 `needsDormitorySetup` 时进入；可保存或跳过 | 宿舍楼搜索与选择（楼栋列表 + 房间号输入），用于电费与洗衣机默认绑定 | `ThudoPageScaffold` 单列居中表单，`< 600px` 紧凑边距，底部“保存 / 跳过”双按钮 |

> 全局过渡态：`ThudoLoadingState`（全屏骨架/加载指示）与 `ThudoErrorState`（全屏错误与重试按钮）。

---

### 1.2 顶层导航主壳与 5 个主 Tab

- **路径与类名**：`lib/features/shell/thudo_app_shell.dart`（`ThudoAppShell`）、`lib/features/overview/overview_page.dart`（`OverviewPage`）
- **5 个顶层 Tab**（`IndexedStack` 保持页面状态 + 首次访问懒加载）：
  - `0 概览`：首页仪表盘
  - `1 课表`：`SemesterSchedulePage`（无数据或降级时回退 `SchedulePage`）
  - `2 课程`：网络学堂核心工作台（降级时回退 `CoursesPage`）
  - `3 服务`：`ServiceCatalogPage`（Bento 分层服务中心）
  - `4 设置`：`SettingsPage`
- **3 档响应式导航断点**：
  - **宽屏（`>= 1100px`）**：左侧固定 `OverviewSidebar`（宽 `244px`，含品牌标识、5 导航项、同步/状态入口）
  - **中屏（`760–1099px`）**：左侧窄栏 `OverviewNavigationRail`（宽 `76px`，图标 + 悬浮提示）
  - **窄屏/移动端（`< 760px`）**：底部 `OverviewBottomNavigation`（5 项常驻底栏）

---

### 1.3 概览主页（Tab 0）及其弹窗/子页

- **顶部状态条**：问候语、当前教学周、数据新鲜度胶囊（点击打开 **新鲜度状态弹窗**，列出各数据源最近同步时间与手动刷新按钮）、编辑布局按钮、手动同步按钮。
- **Hero 双栏主卡（`OverviewHeroCard`）**：
  - **排版**：`>= 600px` 为左右 2 列等宽分栏；`< 600px` 垂直堆叠。
  - **左栏（下一节课）**：课程名、起止时间、教室位置、当前进行/倒计时状态，点击跳至 `Tab 1 课表`。
  - **右栏（焦点待办）**：`36px` `ThudoProgressRing` 完成度环 + 最紧迫截止项标题与剩余时间，点击打开 `CampusTodosPage`。
- **可定制实时速览卡片网格（16 张 Glance 卡片）**：
  - 详细每张卡片的字段与视觉设计见 [卡片与桌面组件清册](./cards-and-widgets-inventory.md)。
  - **卡片点击路由映射**：
    - 课表/明日预览 → 切至 `Tab 1 课表`
    - 网络学堂公告/作业/文件/讨论/动态 → 打开对应 `ServiceWorkspacePage(learn)` 或学堂弹窗
    - 宿舍电费 / 校园卡 / 校园网 / 教务成绩与考试 / 图书馆座位 / 信息门户 / 空教室 → 打开对应 `ServiceWorkspacePage`
    - 宿舍洗衣机 → `LaundryPage`；雨课堂 → `YuketangReadPage`；体育场馆 → `SportsPage`；清华云盘/校车/大礼堂/招聘/图书馆入馆人数 → `PublicCampusServicePage`；校园待办 → `CampusTodosPage`；THOS 待办 → `ThosPendingPage`
- **概览二级子页与弹窗**：
  1. **`CampusTodosPage`**（`lib/features/overview/campus_todos_page.dart`）：汇总网络学堂作业、THOS 待办与用户自定义待办；包含状态筛选胶囊、`_OverdueHomeworkSection`（逾期作业折叠区）、勾选完成、跳转来源；右上角打开 **`_CreateCustomTodoDialog`**（新建标题/截止日期/备注）。
  2. **`OverviewCustomizationDialog`**：自定义概览卡片显示/隐藏、拖拽排序（`ReorderableListView`）、恢复默认二次确认弹窗；点击“添加卡片”打开 **`_ServiceCardPickerDialog`**（按分类挑选可加入首页的服务卡片）。
  3. **`ResidenceSettingsDialog`**：快速修改绑定宿舍楼栋与房间号（联动电费与洗衣机首页卡片）。

---

### 1.4 设置页（Tab 4）及其子弹窗

- **路径与类名**：`lib/features/overview/settings_page.dart`（`SettingsPage`）
- **排版**：单列限宽滚动容器，由 **4 张分组 `ThudoSurface` 卡片** 构成：
  1. **账号与免登录直达（`AccountManagementPanel`，`lib/features/auth/account_management_panel.dart`）**：
     - 展示统一身份账号与网络自助账号状态（`ThudoPulseDot` 在线指示）、切换账号/登出、清除本地缓存。
     - 外观主题模式 `SegmentedButton`（跟随系统 / 浅色 / 深色）。
     - **桌面组件工坊入口** → 打开 **`ThudoWidgetCenterDialog`**（`lib/features/widgets/widget_center_dialog.dart`）：
       - 断点 `>= 860px` 为左配置 + 右实时预览双栏，`< 860px` 为单列堆叠；内含 `ThudoTabs`（`外观与隐私` / `内容与刷新` / `组件预览`），支持 10 种原生桌面小组件（今日课表、待办与 DDL、校园状态、校园概览、考试倒计时、学期进度、宿舍洗衣机、校园网流量、学堂新动态、快捷入口）的小 `2×2` / 中 `4×2` / 大 `4×4` 尺寸实时画布预览（`_WallpaperGridPainter` + `_StudioArcGaugePainter`）、低余额阈值与刷新同步。
     - **免登录直达快捷列表**：修改统一身份密码、个人信息维护、校园卡门禁授权（走 `AuthenticatedWebViewPage`）。
  2. **首页偏好（`HomePreferences`）**：打开概览卡片定制弹窗、默认展开项设置。
  3. **宿舍与校园偏好（`ResidencePreferences`）**：修改绑定宿舍楼与房间号。
  4. **数据状态与版本更新（`DataStatus`）**：缓存统计、检查更新 → 打开 **`AppUpdateDialog`**（`lib/features/update/app_update_dialog.dart`）：展示当前版本 → 目标版本（正式版/测试版标签）、`_ReleaseNotesMarkdownView` 更新日志、下载进度条与取消/自动安装状态流。

---

### 1.5 全局服务快捷弹窗（定义于 `lib/app.dart`）

供概览卡片、快捷命令或跨页调用的独立模态弹窗：

| 弹窗类 / 方法 | 固定 / 最大尺寸 | 展示内容与下游子弹窗 |
| --- | --- | --- |
| `_showTunetLoginDialog` | 宽 `360px` | TUNet 校园网门户认证登录表单 |
| `_TunetStatusDialog` | `620 × 330` | 当前校园网在线状态、IP/流量/时长，支持一键下线（含下线确认弹窗） |
| `_UseregDevicesDialog` | `680 × 460` | 校园网所有在线设备列表（IP、MAC、上下行流量、登录时间），单设备下线（含确认弹窗） |
| `_LibrarySeatDialog` | `800 × 580` | 内嵌 `LibrarySeatBrowser`（座位余量、选座与我的预约） |
| `_InfoNewsDialog` | `720 × 560` | 信息门户资讯速览列表 → 点击条目打开正文详情弹窗（`680 × 480`） |
| `_ClassroomDialog` | `620 × 520` | 教学楼/周次空教室快速查询视图 |
| `ServiceActionDialog` 封装集 | 统一自适应弹窗 | 快捷查看：Usereg 账户与流量明细、网络学堂课程列表、宿舍电费余量与购电历史、校园卡账户与流水 |

---

## 二、课表、校历与网络学堂套件

### 2.1 学期课表（Tab 1）

- **路径与类名**：`lib/features/schedule/semester_schedule_page.dart`（`SemesterSchedulePage`）
- **排版与交互**：
  - 居中限宽 `maxWidth: 1440`，`< 620px` 切换紧凑模式（`compact`）。
  - **顶栏**：学期下拉切换、周次前后翻页（支持键盘快捷键 `←` / `→` / `Home` / `T` 回本周）、自定义日程管理、ICS 导出按钮，以及紧凑的 **「校历」**（打开 `SchoolCalendarPage`）与 **「学期」**（打开 `LearnTermCalendarDialog`）入口。
  - **5×7 缩略周历热力预览**（`_WeekPreviewPainter`）+ 可横向滑动的 `PageView` 周课表主体。
  - **主体时间网格**：周一至周日 7 列 × **14 节次**（`08:00–21:45`）+ 顶部全天事件行（`_AllDayCell`）；课程块按稳定哈希配色，展示课程名、地点、节次、自定义/考试标记。
- **9 个下游弹窗与编辑器**：
  1. `_showSemesterSwitcherDialog`：切换历史/当前学期课表。
  2. `_exportScheduleIcs`：导出标准 `.ics` 日历文件并提示保存路径/分享。
  3. `_AllDayCell` 全天事件弹窗：展开当天全部全天事项与校历标注。
  4. `_showEventDetails`（只读课程/教务事件详情）：课程全称、教师、周次、教室、时间、备注。
  5. `_ScheduleDetails`（可编辑自定义日程详情）：查看详情、触发编辑或删除。
  6. `_ScheduleEditor`（新建/编辑自定义日程）：标题、地点、日期/节次预设快捷键、按周重复规则、批量修改重复系列。
  7. `_CourseMatcher`（课程关联匹配器）：将自定义事件或作业绑定到指定课程。
  8. `_ScheduleManager`（日程管理中心）：按来源/课程分组查看全部日程，支持**已删除日程一键恢复**。
  9. 删除系列二次确认弹窗（仅删本次 / 删除整个重复系列）。

### 2.2 清华校历

- **路径与类名**：`lib/features/school_calendar/school_calendar_page.dart`（`SchoolCalendarPage`）
- **入口**：**Tab 1 课表顶栏「校历」按钮**或服务中心目录。
- **展示内容与排版**：
  - 外层 `ServiceFeatureFrame`（弹窗/嵌入模式 `320–960 × 380–680`）。
  - 顶部 `_SemesterSummaryCard`：学期 `ThudoProgressRing` 进度环 + 4 个关键时间节点 `ThudoTearOffDateBadge`（开学、期中、期末、放假等）。
  - 控制栏：学年、学期、语言（中/英）下拉选择器。
  - 主体：`InteractiveViewer`（支持 `0.5x–5.0x` 双指/滚轮缩放与拖拽）渲染官方高清校历图片。

### 2.3 网络学堂课程详情面板与弹窗

在宽屏（`>= 920px`）下，公告、作业、文件、讨论 4 个面板均支持 `embedded: true` **无壳内联渲染**于 `Tab 2 课程` Master-Detail 右栏，零跳页切换；窄屏（`< 920px`）或概览快捷点击继续以模态/全页打开：

| 弹窗 | 路径与类名 | 尺寸与排版 | 展示内容与下游操作 |
| --- | --- | --- | --- |
| **课程公告** | `lib/features/learn_announcements/learn_announcements_dialog.dart`<br>`LearnAnnouncementsDialog` | `320–820 × 400–660`；顶部课程筛选 + 搜索框 + `全部/未读/重要` 筛选胶囊 + 列表 | 公告标题、发布时间、发布人、未读/重要标记；点击打开 **`LearnAnnouncementDetailDialog`**（富文本块、内嵌图片点击进 `0.5x–5.0x` 缩放弹窗、附件下载/打开/复制链接） |
| **课程作业** | `lib/features/learn_homework/learn_course_homework_dialog.dart`<br>`LearnCourseHomeworkDialog` | 模态框内**列表 ↔ 详情单页切换**；顶部搜索 + `全部/待提交/已提交/已批改` 胶囊 | 作业标题、截止倒计时、分数与状态；详情页展示清洗后的 HTML 题目描述、参考答案、本人提交内容、附件列表，支持一键跳转 WebView 提交 |
| **课程文件** | `lib/features/learn_files/learn_course_files_dialog.dart`<br>`LearnCourseFilesDialog` | `ServiceFeatureFrame` 包装；顶部搜索 + `全部` 与动态 `分类 · <category>` 筛选胶囊 + `ListView` | 文件名、大小、上传时间、新文件 `ThudoPulseDot`、分类标签；支持下载保存、打开与跳转“网络学堂 · 免登录文件页” |
| **课程讨论** | `lib/features/learn_discussions/learn_course_discussions_dialog.dart`<br>`LearnCourseDiscussionsDialog` | `ServiceFeatureFrame` 包装；排序胶囊（`最新回复` / `最新发布` / `最多回复`）+ 搜索 + 帖子列表/详情 | 帖子标题、置顶/未读标签、回复数、发布与最新回复时间、楼层正文；支持打开 **`_NewDiscussionDialog`**（发新帖）与 **`_ReplyDiscussionDialog`**（回复帖子） |
| **学期时间线** | `lib/features/learn_calendar/learn_term_calendar_dialog.dart`<br>`LearnTermCalendarDialog` | 滚动列表容器；顶部 `_CurrentTermProgressCard`（`ThudoProgressRing`）+ 历年 `_TermCard` 列表 | 当前学期进度与起止日期（`ThudoTearOffDateBadge`）、全部 `<N> 个学期` 时间线卡片，支持切换浏览不同学期 |

---

## 三、服务中心、9 大核心工作台与独立服务页

### 3.1 服务中心目录（Tab 3 · 单级唯一分类 + 零分区标题流式画布）

- **路径与类名**：`lib/features/services/service_catalog_page.dart`（`ServiceCatalogPage`）、注册表 `lib/features/services/peer_service_registry.dart`（9 核心工作台 + 24 独立原生服务 + 62 信息门户 WebView，目录渲染时全面去重）
- **扁平化单层排版（零嵌套子分类、零技术泄露标签）**：
  1. **顶栏工具区**：全局实时搜索框 + `_RecentlyUsedStrip`（克制中性色 `surfaceSubtle` 胶囊条，最多 6 项）+ **唯一一级分类栏** `ServiceCategoryFilter`（`全部 / 学习 / 校园 / 网络 / 图书馆 / 教务 / 生活`），统一联动整页全部条目。
  2. **实时概况流（`_LiveGlanceGrid`）**：高信息密度实时状态卡片（`ServiceGlancePreview`），存在核心「图书馆」卡时自动去重隐藏重复的「图书馆馆情」；无多余分区标题。
  3. **统一 4 列服务网格（`_UnifiedServiceTilesGrid`）**：紧接实时卡片下方（`12px` 间距），将全部非实时原生服务、5 个信息门户原生增强入口（已移除与核心「校园资讯」重复的 `校内通知与新闻`）、5 个公共校园入口（「高危业务直达与 93001 公告」已更名为「校内办事与后勤公告」）、以及**去重后的 51 项信息门户直达**无缝合并于同一网格中（已隐藏重复的「我的体育预约」「水木图书馆」及 11 项已有原生页的门户重复项含 `电话查询`；「水木搜索」统一承载馆藏检索与我的图书馆账户；「应用导航与通讯录」副标题收敛为全量 308 项应用导航与全站检索；彻底清除 `[原生]` / `[直达]` / `[免登录]` / `[已有原生页]` 标签，外链仅右侧保留 `14px` `open_in_new` 图标）；未筛选时底部保留单个 `展开其余 N 项` 折叠条，筛选或搜索时直接全量展开。

### 3.2 9 大核心服务工作台（`ServiceWorkspacePage`）

- **路径与类名**：`lib/features/services/service_workspace_page.dart`、`service_workspace_content.dart`、`service_visual_components.dart`
- **统一外框**：`ServicePageHost` 支持自定义 `maxWidth`，工作台统一传入 `maxWidth: null` 释放桌面全宽；全部 9 个工作台均已收敛为单页（移除 `learn` 下重复的 `课表` 及低频 `校历 / 学期时间线 / 课程公告` 顶栏 Tab），自动隐藏冗余二级导航栏。

| 工作台 | 核心视图组件 | 展示内容与视觉原语 | 下游弹窗 / 跳转 |
| --- | --- | --- | --- |
| **1. 网络学堂** | 单页工作台 `_WorkspaceCourses`（宽屏 `>= 920px` 为 Master-Detail 双栏） | 共有学期提至页头只显示一次；左栏 `320px` 高密度课程列表（3px 主题色条 + 紧凑搜索）；右栏全高内联 `作业 / 公告 / 资料 / 讨论` 四合一工作区（窄屏回退紧凑卡片网格） | 窄屏打开 4 大网络学堂子页；校历/学期迁至 Tab 1 课表顶栏 |
| **2. 宿舍电费** | `_WorkspaceElectricityOverview` | `ElectricityMeterGauge`（270° 拟物电表弧形仪表：剩余电量/金额/状态）+ `ElectricityPaymentTrend`（购电与消耗趋势图）+ 历史购电明细 | 宿舍修改弹窗、WebView 在线购电与报修 |
| **3. 校园卡** | `_WorkspaceCampusCardOverview` | 余额主指标 + 6 项账户核心信息（卡号、状态、挂失等）+ 日期区间选择器（最长 31 天）+ `CampusCardBalanceTrend` 余额曲线 + 分类收支流水列表 | WebView 充值/门禁授权 |
| **4. 校园网 Usereg** | `_WorkspaceUseregOverview` | 账户余额 + 3 项核心流量指标 + `ThudoPulseDot` 在线设备列表（单台一键下线）+ 9 项账户详情字段 | 设备下线二次确认弹窗、`UseregLoginPage` |
| **5. 教务与成绩** | `_WorkspaceRegistrarOverview` | 近期考试倒计时 + `RegistrarExamCard` + 成绩搜索与排序 + 3 项 GPA/学分 KPI 卡片 | 教务成绩/课表/考试弹窗、免登录 WebView |
| **6. 图书馆座位** | `WorkspaceLibrarySeatView` + `LibrarySeatBrowser`（`library_seat_browser.dart`） | `_LibrarySemiGaugePainter`（180° 馆区在馆/空闲半圆仪表）+ 馆区/楼层/区域筛选 + 实时座位网格（状态色块） | 选座确认操作弹窗、`_LibraryMyReservationsDialog`（我的预约 + 取消确认弹窗） |
| **7. 信息门户资讯** | `WorkspaceInfoNewsView` | 3 个子视图 Tab（全部通知 / 我的收藏 / 我的订阅）+ 搜索与分类 | 资讯正文详情弹窗、`_AddInfoSubscriptionDialog`、删除订阅确认弹窗 |
| **8. 空教室查询** | `WorkspaceClassroomView` | 教学楼下拉 + 教学周选择 + **6 时段 `ThudoSegmentedBar`** 占用分布条 + 42 槽位（7 天 × 6 节）可展开空教室网格 | 展开各教室详情与容量 |
| **9. 二次验证兜底** | `_WorkspaceVerificationPage` | 当某核心工作台会话失效或触发 2FA 时，内联展示验证表单与重试按钮 | 验证完成后原地恢复工作台 |

### 3.3 服务详情兜底页、云盘同步与宿舍洗衣机

| 页面 / 弹窗 | 路径与类名 | 入口与下游跳转 | 展示内容与排版布局 |
| --- | --- | --- | --- |
| **服务详情页** | `lib/features/services/service_detail_page.dart`<br>`ServiceDetailPage` | 当某服务无独立工作台或需查看服务说明/认证入口时打开 | `ThudoPageScaffold(maxWidth: 1440)` 单层版心（移除冗余 `ThudoContent` 嵌套）；展示服务状态胶囊、说明文本、`_DetailEntriesCard` 关联信息项（`>= 860px` 最多 3 列、`>= 500px` 2 列），以及对应认证按钮 |
| **清华云盘同步弹窗** | `lib/features/services/cloud_sync_dialog.dart`<br>`CloudSyncDialog` | 云盘文件浏览器触发本地目录与清华云盘双向同步 | `ThudoDialog` 模态框；顶部同步状态摘要胶囊（`有差异` / `仅本地` / `仅云盘` / `已同步` 计数）+ 复选框文件对比列表（`_CloudSyncFileCard`）+ 批量拉取/上传进度指示与错误 `ThudoAlertBanner` |
| **宿舍洗衣机页** | `lib/features/services/laundry_page.dart`<br>`LaundryPage` | 概览洗衣机卡 / 服务中心 L0 卡片 | `maxWidth: 1120` 限宽流式布局；极简单行楼栋头 + 收藏楼栋快捷条（按需显示）+ 单行状态摘要/仅看空闲条 + 设备类型胶囊筛选 + 按楼层分组的高密度扁平卡片网格（`_CompactLaundryTile`，主标题直接展示「洗衣机 / 烘干机 / 洗鞋机」并屏蔽无意义硬件编号，配等宽倒计时与线性进度条）；点击切换楼栋打开 **`_LaundryBuildingsDialog`**（响应式宽高，支持搜索 + 5 大片区筛选） |

---

## 四、扩展校园服务、雨课堂与 P2 只读视图

### 4.1 7 大公共校园直读页（`PublicCampusServicePage`）

- **路径与类名**：`lib/features/services/extra_campus_services_page.dart`（`PublicCampusServicePage`，按 `PublicCampusServiceKind` 枚举分发，统一采用 SWR 缓存优先 + 后台刷新策略）

| `PublicCampusServiceKind` | 展示内容 | 排版布局与下游弹窗 |
| --- | --- | --- |
| `libraryTraffic`（图书馆入馆人数） | 各馆区实时在馆人数、空余座位数、饱和度百分比 | 顶部总占有率进度条 + 3 项 KPI 卡片 + 分馆区列表 |
| `cloud`（清华云盘） | 云盘快捷启动、服务器状态与配额信息、个人/群组资料库浏览器 | `>= 600px` 顶部 2 列分栏（启动操作 + 服务器信息），下方内嵌 **`CloudLibrariesBrowserCard`**（跨库搜索、目录树浏览、上传冲突确认弹窗、临时下载链接弹窗、触发 `CloudSyncDialog` 与 **`CloudShareLinksDialog`** `580×400`） |
| `hall`（新清华学堂 / 大礼堂演出） | 演出海报、日期、场馆、票价与开票状态 | 撕页日期卡片列表 → 点击打开 **`_HallEventDetailDialog`**（宽 `600px`，海报 + 状态胶囊 + 温馨提示 + 清洗后 HTML 简介） |
| `career`（就业中心宣讲与招聘） | 近期宣讲会时间/地点/企业 + 招聘职位列表与**招聘信息分类精选** | 上部宣讲会列表 + **`CareerJobPostTabsSection`**（接入 `client.career.jobPostTabs` 分类标签切换）→ 点击职位调用 `client.career.jobPostDetail` 打开职位详情弹窗 |
| `discover`（水木搜索 / 图书馆借阅） | 当前借阅列表（支持一键续借）+ 馆藏快捷搜索 | 顶部借阅摘要与搜索栏 → 点击账户入口打开 **`DiscoverLibraryAccountDialog`** |
| `bus`（校园巴士） | 首末班运营时间、各线路站点进度与最新停运/调整公告 | 运营时间概览 + `_ShuttleRouteStopBar` 横向站点条 + 公告列表 |
| `campusExtras`（校园扩展查询） | 校外电子资源导航、清华大学规章制度检索、教学楼教室/研讨间概览、档案去向查询 | 由 **`CampusExtrasOverviewSection`** 聚合 4 项 `client.campusExtras.*` 直读接口；已在 `ServiceCatalogPage` 的 `_publicCampusEntries` 中暴露独立入口 |

### 4.2 选课直读、水木图书馆账户、雨课堂与清华邮箱

| 页面 / 弹窗 | 路径与类名 | 布局与尺寸 | 展示内容与下游操作 |
| --- | --- | --- | --- |
| **选课直读弹窗** | `extra_campus_services_page.dart`<br>`CourseSelectionReadDialog` | 模态框宽 `320–1140px`；**宽屏（`>= 860px`）左右双栏工作台**（左 `flex: 3` 课程目录 + 右 `flex: 2` 已选课程与志愿单）；窄屏等宽三态胶囊切换 | `课程目录`（含余量容量条）与 `已选课程` / `志愿单` 同屏对照，附官方选课系统免登录 WebView 直达 |
| **图书馆账户弹窗** | `extra_campus_services_page.dart`<br>`DiscoverLibraryAccountDialog` | 模态框宽 `320–1080px`；**去 5 Tab 高密度单页**（顶部三等宽 KPI 摘要条 + 宽屏 `>= 820px` 有预约/欠费时双栏，标题栏提供轻量「馆藏检索」入口） | 并行加载 `当前借阅`（含一键/单本续借）、非空时展示 `我的预约`（含取消确认弹窗）与 `欠费记录`、下方可折叠 `借阅历史`（0 条分类不再占空态页） |
| **雨课堂主页面** | `lib/features/services/yuketang_read_page.dart`<br>`YuketangReadPage` | **响应式分栏**：`>= 760px` 为左 `320px` 课程列表 + 右侧动态列表的 **Split-Pane**；`< 760px` 为单栏下钻 | 课程列表含活跃指示；右侧顶部为可点击筛选的 `ThudoSegmentedBar`（按课件/习题/回放等类型过滤）+ `ThudoPulseDot` 进行中提示；点击动态打开 **`_YuketangActivityDetailDialog`**（宽 `480px`，展示回放/课件/卡片及习题页 `ThudoSegmentedBar`） |
| **清华邮箱弹窗** | `lib/features/services/p2_campus_read_views.dart`<br>`CampusMailReadDialog` | `680 × 480` 模态框；列表 ↔ 正文单页切换 | 顶部邮箱账户栏 + 文件夹切换（收件箱/已发送等）+ 邮件列表；详情视图支持标为已读/星标、查看正文与附件 |

---

## 五、教务、学业扩展与校园生活扩展

### 5.1 教务只读弹窗套件（`lib/features/registrar/registrar_read_pages.dart`）

| 弹窗 / 页面 | 尺寸与排版 | 展示内容与下游跳转 |
| --- | --- | --- |
| `RegistrarGradesActionDialog` | `620 × 460` 弹窗 | 顶部 `_RegistrarGpaArcPainter`（GPA 弧形表盘）+ 3 项 KPI（总学分/GPA/课程数）+ `ThudoSegmentedBar` 成绩分布条 + 2 列课程成绩网格；支持学期切换弹窗与 3 个官方教务 WebView 入口 |
| `RegistrarScheduleActionDialog` | `700 × 520` 弹窗 | 教务原始课表核对列表（课程号、课序号、学分、上课时间地点、教师） |
| `RegistrarExamsActionDialog` | `700 × 500` 弹窗 | `RegistrarExamCard` 列表（含 `ThudoTearOffDateBadge` 撕页日期与倒计时）；可打开 **`_RegistrarExamCourseLookupDialog`** 按课程号检索考场，以及 2 个官方 WebView 入口 |
| `RegistrarUnsupportedPage` | 居中提示卡片 | 针对暂不支持原生直读的教务子系统，提供说明与免登录 WebView 直达 |

### 5.2 学业扩展聚合页与独立子页（`lib/features/academic_extra/academic_extra_page.dart`）

聚合入口 **`AcademicExtraPage`** 提供 **6 个**顶部 Tab（原有 4 项独立子页 + 新增 2 项 ZHJW/BYLX 原生 Tab，共接入 **10 项** `client.infoPortal` 教务/毕业离校端点）：

1. **`ProgramCompletionPage`（培养方案与毕业审核）**：宽屏（`>= 960px`，`maxWidth: 1440`）为 **左侧 `340px` 学分总览（`64px` `ThudoProgressRing` + 补齐待修底轨的 `ThudoSegmentedBar` + 必修/限选/任选统计）+ 右侧默认展开的 2 列课程组网格**；原顶部 4 按钮外链框收拢至右上角 `官方入口` 下拉菜单，支持打开 **`_GraduateFullPlanDialog`**（完整培养方案树）与 **`GraduateProgressAndSelfPrintPage`**（纵向 `Stepper` + 3 模式自助打印/英文成绩单下载）。
2. **`PhysicalExamPage`（体测成绩）**：`68px` 总分 `ThudoProgressRing` + 宽屏 2 列 `ThudoCardGrid` 展示各体测单项成绩与达标进度条。
3. **`AssessmentPage`（教学评估）**：宽屏 2 列 `ThudoCardGrid` 展示待评/已评课程；点击未评课程打开 **`_AssessmentFormDialog`**（含星级/分值 `_ScorePicker` 与主观评价输入，直接提交评教）。
4. **`CourseScoreLookupPage`（课程成绩查询）**：双模式切换（按课程/按学期）快速检索历史成绩明细。
5. **`学籍与教务`（`_ZhjwAcademicServicesTab`）**：宽屏（`>= 960px`）默认展开卡片列表，覆盖 6 项 ZHJW 端点：`allCompletedGrades`（全部已修成绩）、`studentStatusInfo`（学籍信息）、`openOfficeHours`（开放办公时间）、`cetTicketInfo`（四六级准考证）、`majorTrainingPlan`（专业培养方案）与 **`studentPhotoBytes`（学生证件照，隐私门控按需加载**——默认隐藏且不拉取，仅在用户显式点击后加载）。
6. **`论文与毕业`（`_ZhjwThesisGraduationTab`）**：宽屏（`>= 960px`）默认展开，覆盖 4 项 BYLX/毕业端点：`thesisReviewStatus`（论文送审状态）、`thesisDefenseInfo`（论文答辩信息）、`graduationPreApplyStatus`（毕业预申请状态）与 `graduationClearanceStatus`（毕业离校手续进度）。

### 5.3 校园生活扩展聚合页与独立子页（`lib/features/campus_life_extra/campus_life_extra_page.dart`）

聚合入口 **`CampusLifeExtraPage`** 提供 **5 个**顶部 Tab（前 3 个子模块均可独立打开，后 2 个为新增只读 Tab）：

1. **`ReservesPage`（教参服务）**：课程教参检索与列表 → 点击图书打开 **`_ReserveBookDetailSheet`**（`560 × 540`，封面、馆藏副本/电子教参阅读入口与章节目录）。
2. **`LibraryRoomsPage`（图书馆研读间预约）**：响应式 `1 / 2 / 3` 列研读间网格；每张卡片含 **`08:00–22:00` 7 时段 `ThudoSegmentedBar`** 可用分布条；下游弹窗为 **`_LibraryRoomReserveDialog`**（选时段/同行人预约）与 **`_LibraryRoomCancelDialog`**（取消已有预约）。
3. **`DormWaterPage`（宿舍桶装水）**：按宿舍楼查询送水站联系方式与配送范围、水品牌 `Wrap` 标签展示 + 3 步订水指引。
4. **`教室借用`（`_ClassroomApplicationsTab`）**：通过 `classroomMyApplicationsProvider`（`client.classrooms.myApplications`）只读展示个人教室借用申请记录与审核状态。
5. **`历史评教`（`_HistoryEvaluationsTab`）**：通过 `assessmentHistoryEvaluationsProvider`（`client.assessment.historyEvaluations`）只读展示过往学期已完成教学评估记录。

---

## 六、体育预约、财务中心与在线服务大厅 THOS

### 6.1 体育场馆预约（`lib/features/sports/sports_page.dart`）

- **主页面**：`SportsPage`（`ThudoPageScaffold` 包装）
- **单页协同布局（移除 2 Tab 切换）**：
  - **宽屏（`>= 960px`）3:2 双栏**：左栏主区直接展示场馆/日期筛选与实时时段余量；右栏常驻「我的近期预约 + 信用分（100/100）+ 新系统历史预约」，选场次时实时对照个人预约，彻底消除空 Tab 留白。
  - **窄屏（`< 960px`）**：顶部渲染紧凑的「我的预约与信用」折叠摘要卡（`ValueKey('sports-mobile-summary-card')`，展示预约数与信用分，点击展开查看预约、信用与历史；`initialTabIndex == 1` 时默认展开），下方直接展示场馆余量。
  - **场馆余量区**：
    - `_QueryControlsCard`：场馆预设、快捷日期胶囊（`今天` / `明天` / `后天` 及日历选择）、收藏与自定义编号、`矩阵` / `列表` 视图模式切换（`_ViewModeChip`）。
    - `_VenueSummaryCard`：场馆余量汇总与已绑定联系电话入口；场地时段主体支持矩阵网格或 `_SlotCard` 列表，并可通过 **`_SportsPeriodAvailabilityDialog`** 查看跨场地分时段余量。
  - **预约记录与信用边栏/折叠区**：
    - `_RecordsSection`（当前有效预约 `_ReservationRecordCard`，支持退订确认）、`_SportsCreditSection`（信用分环与违约记录）与 `_SportsHistorySection`（按年份筛选的新系统历史预约 `_SportsHistoryRecordCard`）。

### 6.2 财务中心（`lib/features/finance/finance_page.dart`）

- **主页面**：`FinancePage`（顶部 **4 Tab**：`研究生补助` / `银行缴费` / `电子发票` / **`综合财务`**，版心放宽至 `1440`；原顶部 4 按钮外链条已收拢至右上角 `财务直达` 下拉菜单，宽屏卡片升级为 2 列 `ThudoCardGrid`），同时暴露 3 个独立路由页 **`GraduateIncomePage` / `BankLedgerPage` / `InvoicesPage`**。
- **各 Tab 展示内容与排版**：
  1. **研究生补助（`_GraduateIncomeTab`）**：时间范围筛选胶囊（`近一年` / `<今年>` / `<去年>`）+ 3 项汇总 KPI 卡（`实发合计` / `扣税合计` / `发放笔数`）+ **`_MonthlyStackedBarPainter` 月度补助发放趋势堆叠柱状图**（应发/扣税/实发）+ `_GraduateIncomeCard` 明细卡片列表。
  2. **银行缴费（`_BankLedgerTab`）**：流水笔数与金额汇总 + `_BankReceiptCard` 银行缴费回单卡片列表。
  3. **电子发票（`_InvoiceListTab`）**：`_InvoiceRecordCard` 发票记录列表 → 点击打开 **`_InvoiceDetailDialog`**（展示发票代码/号码、开票日期、金额明细、PDF/OFD 预览与下载链接）。
  4. **综合财务（`_BankExtendedQueriesTab` · 严格只读）**：接入 **7 项 `BankClient` 查询**（`tuitionPaymentInfo` 学费缴纳、`bankAccountInfo` 绑定银行账号、`dormFeeInfo` 住宿费、`stipendAidQuery` 助学金/资助、`graduateIncomeSummary` 研究生收入汇总、`medicalInsuranceInfo` 医保信息、`financeComprehensiveSummary` 综合财务概览）；银行账号经 `maskSensitiveBankAccount` 脱敏展示，不含任何原生扣款/转账操作，缴费统一通过 `CampusWebViewRegistry.flowTuitionAndDormPayment` 与 `flowElectronicFeeHall` 路由至免登录 WebView。

### 6.3 在线服务大厅 THOS（`lib/features/thos/`）

| 页面 | 路径与类名 | 展示内容与排版 |
| --- | --- | --- |
| **待我处理** | `lib/features/thos/thos_pending.dart`<br>`ThosPendingPage` | `ThudoPageScaffold` 单列列表；顶部进度环 + 可展开 `ExpansionTile` 审批/办理事项卡片（流程号、发起人、当前节点、提交时间），点击跳转“在线服务系统 · 待办办理” WebView；底部新增紧凑「已办与其他事项」直达入口卡（不增加首屏额外请求） |
| **我的办事进度** | `lib/features/thos/thos_task_lists.dart`<br>`ThosTaskListsPage` | **非空分类统一单页**（移除 4 个独立空态切换页）：顶部 4 类紧凑统计条（0 条分类不再占空态页）+ 仅对非空分类渲染 `ThudoEqualRow` 过滤胶囊与分组卡片列表，支持阶段步骤按需展开与跳转“在线服务系统 · 办事详情” WebView |
| **在线服务目录** | `lib/features/thos/thos_services.dart`<br>`ThosServicesPage` | 顶部搜索框 + `仅看当前开放办理 (<count>)` 筛选胶囊（配 `ThudoPulseDot` 开放指示）+ 服务事项卡片列表，点击通过 WebView 发起办理 |

---

## 七、信息门户增强页、公共服务与免登录 WebView

### 7.1 信息门户 6 大原生增强页（`lib/features/info_portal/`）

| 页面 | 类名与路径 | 排版与 Tab 结构 | 展示内容与下游弹窗 |
| --- | --- | --- | --- |
| **门户工作台** | `InfoWorkbenchPage`<br>`info_workbench_page.dart` | **单页宽屏双栏工作台**（移除顶层 3 Tab，版心 `1440`，顶部校历汇总条 + 等宽分组定位锚点，`>= 960px` 左待办/倒计时/登录安全 + 右站内消息 + 底部常用应用通栏网格；窄屏纵向流式排布） | **待办与倒计时**：跨系统待办/已办切换 + 重要倒计时 + `_UserProfileCompactHeader` + `_AcademicCalendarBanner` + `_FavoriteDepartmentsStrip` + `_LoginSecuritySection` + 偏好设置与中英文切换<br>**站内消息**：未读/已读紧凑切换，点击打开 **`_MessageDetailSheet`**（`580 × 520`）<br>**常用应用**：响应式 `1 / 2 / 3` 列网格，支持收藏排序与常用服务列表 |
| **校内活动日历** | `InfoEventsPage`<br>`info_events_page.dart` | 搜索栏 + **周视图（`eventWeekCalendar`）** + 动态分类/院系/已订阅/**全部收藏 / 按日收藏 / 按月收藏**筛选 + 按日期分组列表（`ThudoTearOffDateBadge` + 批量富媒体预览 `eventMedia`） | 点击活动打开 **`_EventDetailDialogBody`**（`580 × 560`，支持**附件直达 `eventAttachmentUrl`** 与导出 `.ics`）；右上角打开 **`_EventSubscriptionRulesDialog`**（`580 × 660`，管理自动订阅规则） |
| **校园资讯** | `ThuKitNewsPage`<br>`info_news_page.dart` | 4 胶囊视图：`全部通知` / **`最新动态`（`recentNews`）** / `我的收藏` / `我的订阅` + **轮播横幅（`newsBanner`）** + 发布单位（`newsDepartments`）/子分类（`newsSubcategories`）筛选（服务大厅已去重收敛至核心「校园资讯」） | 点击资讯打开 **`ThuKitNewsDetailDialog`**（`640 × 460`，支持 **AI 翻译 `aiTranslateNews`**、**富媒体预览 `newsMedia`**、点赞/收藏/附件下载）；添加订阅打开 **`_AddSubscriptionDialog`**（宽 `440px`） |
| **门户全站导航** | `InfoPortalDirectoryPage`<br>`info_portal_directory_page.dart` | 顶部紧凑 `ThudoEqualRow` 三态切换（移除重型 `ThudoTabs`）：`应用导航` / `院系服务与电话` / `全站搜索` | **应用导航**：接入为你推荐、全校热门、院系热门与我的点赞；点击查看 **`_PortalAppDescriptionDialog`**（宽 `500px`）<br>**院系服务与电话**：顶部新增全宽按钮直达 `PhonebookPage`（`93001 校内电话查号`），下方保留院系办事搜索与可折叠电话簿<br>**全站搜索**：5 类结果计数胶囊 + 搜索历史 + 分页列表 |
| **一站式办事大厅** | `InfoServiceHallPage`<br>`info_service_hall_page.dart` | **统一单页列表**（移除顶栏重型 `ThudoTabs`）：顶部 `_ServiceHallStatsBar` + 等宽三态筛选胶囊（`全部事项` / `常用服务` / `收藏服务`）+ 热搜提示/大厅公告 + 51 个部门/对象/办理方式筛选 + 分页 | 事项卡片支持查看办事指南或通过 `CampusWebViewRegistry.infoRoamingUrl` 免登录 WebView 发起办理 |
| **院系与单位主页** | `InfoDepartmentPage`<br>`info_department_page.dart` | 单位快捷标签 + 部门代码输入检索 + 院系子站概览/轮播横幅/栏目列表 | 接入 `departmentInfo` / `departmentRotations` / `departmentColumns` 及收藏管理（`addDepartmentFavorite` / `removeDepartmentFavorite`），已接入 `ServiceCatalogPage` |

### 7.2 公共校园 3 大独立页（`lib/features/public_campus/`）

| 页面 | 类名与路径 | 排版布局与交互 |
| --- | --- | --- |
| **校园电话簿** | `PhonebookPage`<br>`phonebook_page.dart` | 单页 4 级下钻视图 + 顶部面包屑导航条：一级单位 → 二级部门 → 号码列表 / 别名检索，电话号码以可一键复制的胶囊按钮呈现 |
| **校医院药品查询** | `HospitalMedicinePage`<br>`hospital_medicine_page.dart` | 版心 `1440`；挂号与报销外链收拢至右上角 `校医院服务` 下拉菜单；主体为 3 大药品分类切换 + 热门搜索快捷胶囊 + 含价格/规格/产地的药品卡片分页列表 |
| **电子资源导航** | `EcollectionPage`<br>`ecollection_page.dart` | 2 Tab（`ThudoTabs`）：**`期刊导航`**（A–Z 首字母 + 学科筛选 + 分页，展示 ISSN/eISSN 与在线访问）与 **`数据库导航`**（A–Z + 数据库类型筛选 → 点击打开 **`_DatabaseDetailDialog`** 查看访问说明与直达链接） |

### 7.3 高危业务安全跳转中心与免登录 WebView

| 组件 | 路径与类名 | 展示内容与排版布局 |
| --- | --- | --- |
| **WebView 安全跳转中心** | `lib/features/public_campus/campus_webview_hub_page.dart`<br>`CampusWebViewHubPage` | 断点 `>= 720px` 适配多列网格；顶部提供**实时关键词搜索框**与按业务域分组筛选胶囊（`全部` + 各业务域计数），主体集中展示 **`CampusWebViewCatalog` 全部 26 项标准高危与审批流程**（支付/学费结账、校园卡充值、改密、访客报备、户籍、学位申请、后勤与审批等，严格 WebView-Only）及 `93001 后勤综合服务平台` 快捷链接与公开公告 |
| **免登录 WebView 容器** | `lib/core/webview/authenticated_webview_page.dart`<br>`AuthenticatedWebViewPage`<br>注册表：`campus_webview_registry.dart` | `ThudoPageScaffold` 顶部工具栏（标题、后退/前进/刷新/在系统浏览器打开）+ 全屏 `WebViewWidget`；进入时自动显示“正在同步校园登录态”加载遮罩，向目标域注入已认证 Cookie/Ticket，承接 **26 项标准高危/审批 WebView-Only 流程**（`allCanonicalFlowKeys`）与 75 项门户及校园系统目标（详见 [ThuKit 新能力集成与 WebView 安全边界](./thukit-sdk-and-webview-boundary.md)） |

---

## 八、全应用排版与视觉规范速查

- **全局内容宽与密度**：
  - `ThudoBreakpoints.maxContentWidth = 1440`、`wideContentWidth = 1600`（核心工作台 `ServiceWorkspacePage` 传 `maxWidth: null` 释放全宽）；全站二级功能页版心统一放宽至 `1440`。
  - 桌面端页边距 `24 × 20`（`expanded >= 840px`），`ThudoSurface` 默认内边距 `16px`，统一卡片圆角 `16px`。
  - 深色模式采用 Dark Editorial Utility 3 阶中性冷黑表面（Canvas `#0D0E12` → Subtle `#14161D` → Raised `#1B1E28`，边框 `#2B2F3E`，高对比文字 `#ECEEF4`），清华紫 `#6A1B7A` 仅作焦点主色。
- **全局响应断点**：
  - 顶层主壳：`>= 1100px` 左侧栏（`244px`） / `760–1099px` 窄轨（`76px`） / `< 760px` 底栏
  - 课程工作台 Master-Detail：`>= 920px` 左 `320px` 课程列表 + 右全高内联四合一详情区
  - 培养方案 / 信息门户工作台 / 教务展开卡：`>= 960px` 双栏看板或默认展开
  - 桌面组件工坊：`>= 860px` 双栏配置+预览
  - 雨课堂分栏：`>= 760px` Split-Pane（左 `320px` + 右主区）
  - 通用卡片/表单紧凑阈值：`600px`（登录、宿舍引导、Hero 双栏、云盘头）、`620px`（课表网格）、`720px`（WebView Hub）
- **高频自定义视觉原语**（`lib/core/ui/` 与各模块 `CustomPainter`）：
  - 环形/弧形进度与仪表：`ThudoProgressRing`、`ThudoArcGauge`、`_RegistrarGpaArcPainter`、`ElectricityMeterGauge`、`_LibrarySemiGaugePainter`、`_MiniRingGaugePainter`、`_StudioArcGaugePainter`
  - 时间与分布组件：`ThudoTearOffDateBadge`（撕页日历）、`ThudoSegmentedBar`（空教室/成绩/研读间/雨课堂占比条）、`_MonthlyStackedBarPainter`（月度堆叠柱图）、`_WeekPreviewPainter`（5×7 周历热力图）、``_CompactLaundryTile`（极简扁平线性进度条）
  - 状态与容器体系：`ThudoPageScaffold`、`ServiceFeatureFrame`、`ThudoSurface`、`ThudoDialog`、`ThudoFilterPill`、`ThudoStatusPill`、`ThudoPulseDot`

---

## 九、第一轮全量页面 UX / 人体工程学升级记录（已完成）

针对全应用 28 个高频页面与弹窗，已完成第一轮「压平头重脚轻、降低操作摩擦、提升信息密度与视觉美感」重构：

- **信息门户 5 页**（`info_workbench_page` / `info_events_page` / `info_news_page` / `info_portal_directory_page` / `info_service_hall_page`）：
  - 概览 Tab 将「跨系统待办」与「重要倒计时」提至首屏核心位，精简校历条并压缩个人信息/收藏部门为紧凑次级条带；
  - 活动日程与办事大厅压平多层筛选头（部门/办理方式折叠进带计数的胶囊开关），统计栏缩为纤细单行指标带，并新增列表触底自动加载；
  - 站内消息/活动/新闻详情弹窗全面升级为响应式视口尺寸与段落化排版；院系电话胶囊新增 `1.4s` 绿色勾选复制反馈。
- **公共校园 4 页**（`ecollection_page` / `phonebook_page` / `hospital_medicine_page` / `campus_webview_hub_page`）：
  - 电子资源 27 枚 A–Z 首字母按钮重构为单行横向紧凑滚动条；
  - 电话簿搜索框支持输入时本地实时过滤当前单位/科室，并强化号码胶囊视觉焦点；
  - 校医院挂号与报销双横幅压平为单行双入口快捷栏，药品列表支持触底自动加载；WebView Hub 与 93001 链接升级为 1/2/3 列自适应紧凑网格。
- **体育、财务与 THOS 5 页**（`sports_page` / `finance_page` / `thos_pending` / `thos_task_lists` / `thos_services`）：
  - 体育预约压平顶部控制与汇总卡，新增**「仅看可预约」**一键过滤胶囊并强化矩阵/列表状态对比度与等宽时间字体；
  - 财务中心压缩 KPI 与堆叠柱图高度（`148 → 108`），金额统一大号等宽右对齐，发票详情弹窗响应式化；
  - THOS `ExpansionTile` 展开区纯文本键值对升级为结构化元信息容器与等宽流程号/状态胶囊。
- **教务、学业扩展与校园生活 3 文件**（`registrar_read_pages` / `academic_extra_page` / `campus_life_extra_page`）：
  - 课程评教弹窗新增顶部**「一键全满分（好评）」**与「清空/重置」快捷填充条；
  - 图书馆研读间预约新增**「今天 / 明天 / 后天」**快捷日期胶囊；宿舍订水 3 步指引升级为编号步骤条；
  - 教务成绩/课表/考试弹窗升级为宽屏响应式（最宽 `960–1020px`，成绩支持 3 列网格），单课考试查询新增已加载考试快捷点选预填课号。
- **扩展服务、雨课堂与清华邮箱 3 文件**（`extra_campus_services_page` / `yuketang_read_page` / `p2_campus_read_views`）：
  - 清华云盘将 `CloudLibrariesBrowserCard` 置顶至首屏，Seafile 版本/启动卡压缩至底部单行状态条；
  - 校园班车新增**「按站点搜索线路」**并在站点条中高亮命中站；
  - 清华邮箱升级为宽屏（`>= 760px`）**左右 Split-Pane 分栏阅读**（最高 `920×640`）；雨课堂新增**「仅看进行中/未完成」**筛选与触底自动加载。
- **核心工作台、图书馆座位与服务详情 3 文件**（`library_seat_browser` / `service_workspace_content` / `service_detail_page`）：
  - 图书馆座位网格上方新增**「仅看可用」**与**「有插座」**一键快捷筛选条；
  - 空教室展开后的 42 胶囊 `Wrap` 升级为 **7 天 × 6 大节紧凑热力矩阵表**，新增**「仅看此刻空闲」**开关；
  - `ServiceDetailPage` 升级为宽屏双列结构化卡片网格与语义状态胶囊。
- **网络学堂 5 大弹窗**（`learn_announcements` / `learn_homework` / `learn_files` / `learn_discussions` / `learn_calendar`）：
  - 宽屏弹窗放宽至 `860–920px`；作业详情引入 `_HomeworkStructuredContent` 结构化段落/列表/编号步骤渲染并强化 `<=48h` 临近截止视觉对比；文件页新增「仅看新文件」胶囊与高密度 2 行卡片；学期时间线支持宽屏 2 列网格。

---

## 十、第二轮全量页面 UX / 人体工程学升级记录（已完成）

针对第一轮之后的其余 20 个核心界面、认证引导页、全局服务弹窗与内置浏览器容器，已完成第二轮「响应式视口全覆盖、快捷操作降摩擦与排版密度精修」升级：

- **图书馆座位与体育场馆 2 文件**（`library_seat_browser` / `sports_page`）：
  - 图书馆座位快捷筛选条新增**「空闲+插座优先」**智能排序胶囊（`library-sort-smart-toggle`），按「可用且有插座 > 可用 > 不可用」自动置顶；
  - 体育场馆查询区新增**「收藏 / 已收藏」**星标快捷按钮（`sports-favorite-venue-toggle`），已收藏场馆自动置顶至预设胶囊条最前方。
- **学期课表、日程编辑器与清华校历 3 文件**（`schedule_editor` / `semester_schedule_page` / `school_calendar_page`）：
  - 日程编辑器「按周重复」补充**「前8周 / 后8周」**半学期快捷预设（`weekCount >= 16`），表单分组收敛为 `ThudoSurface`，4 个子弹窗全面升级为响应式视口尺寸；
  - 课表「切换学期」与「导出课表 ICS」弹窗升级响应式宽高与紧凑汇总样式；
  - 校历页压平 `_SemesterSummaryCard`（宽屏单行横向）与密集同行筛选栏，显著释放下方 `InteractiveViewer` 高清校历图可视高度。
- **服务中心目录、宿舍洗衣机与清华云盘同步 3 文件**（`service_catalog_page` / `laundry_page` / `cloud_sync_dialog`）：
  - 收紧服务中心 L0–L3 Bento 区块与顶部控制区留白，优化 L3 信息门户分组切换托盘与展开/收起按钮；
  - 极简化洗衣机顶部（去除重复副标题、3 组圆环仪表与楼层分布大面板），彻底去除拟物滚筒，改用按楼层分组的高密度扁平进度条卡片（`_CompactLaundryTile`，主标题直接显示「洗衣机 / 烘干机 / 洗鞋机」并屏蔽无意义硬件编号）；楼栋切换弹窗响应式化；
  - 清华云盘同步升级为响应式大视口（最大 `920 × 860`），新增**「仅看有差异」**筛选胶囊与**「全选差异项」**一键批量勾选，收紧单条同步文件卡片行高。
- **概览待办、首页定制与设置页 4 文件**（`campus_todos` / `overview_customization_dialog` / `overview_destination_pages` / `account_management_panel`）：
  - 新建自定义待办弹窗新增**「今天 / 明天 / 本周日」**一键截止日期胶囊与响应式宽度；
  - `OverviewCustomizationDialog` 与 `_ServiceCardPickerDialog` 改为视口比例响应式高度，收紧拖拽排序与卡片勾选密度；
  - 收紧设置页 4 张分组卡片内边距与行距，账号安全免登录直达区宽屏自动呈现 3 列等宽胶囊行。
- **认证引导流、应用更新与桌面组件工坊 6 文件**（`login_page` / `second_factor_page` / `usereg_login_page` / `dormitory_onboarding_page` / `app_update_dialog` / `widget_center_dialog`）：
  - 统一认证 4 页在 `<600px` 窄屏与桌面端的卡片圆角、内边距与状态条层级，收紧宿舍楼栋选择区视觉密度；
  - 应用更新弹窗升级为响应式宽高，新增 `当前版本 → 新版本` 对比胶囊（`_VersionTransitionPill`）与带滚动条的 Markdown 更新日志容器；
  - 桌面组件工坊优化宽/窄屏预览画布留白与 `ThudoSurface` 分组配置卡片紧凑度。
- **全局服务弹窗与免登录安全 WebView 2 文件**（`app.dart` / `authenticated_webview_page`）：
  - `lib/app.dart` 新增 `_responsiveDialogMetrics` 统一替换全部全局服务弹窗（TUNET、Usereg、图书馆座位、信息门户新闻、教室查询及 `ServiceActionDialog` 封装集）的硬编码宽高并收紧内部密度；
  - `AuthenticatedWebViewPage` 顶部工具栏新增**「复制链接」**按钮（含 Toast 反馈）、安全锁徽章与域名同行展示、`2.5px` 平滑加载进度条及居中 `ThudoSurface` 登录态同步卡片。

---

## 十一、第三轮信息架构扁平化、暗色高密度与工作台重构记录（已完成 · `1470006..0c2f5a0`）

针对「多层嵌套分类、跨页重复导航、宽屏死黑留白、开发者技术标签泄露与培养方案进度条失真」问题，已完成系统性架构与美学重构：

- **设计系统与深色密度升级（`1470006`）**：
  - 升级深色模式为 Dark Editorial Utility 3 阶冷黑表面（`#0D0E12 / #14161D / #1B1E28`，边框 `#2B2F3E`），收紧 `expanded` 页边距（`40/32 → 24/20`）与 `ThudoSurface` 内边距（`24 → 16`），提升 `maxContentWidth` 至 `1440`（`wideContentWidth = 1600`），并为 `ThudoSegmentedBar` 新增 `total` 总量底轨支撑。
- **「校园服务」单级扁平化与全面去重（`4346147`）**：
  - 彻底移除二级子分类标题、信息门户独立 4 Tab 栏及 `实时概况 / 常用服务 / 信息门户` 分区头，全页仅保留顶部唯一一级分类栏（`全部 / 学习 / 校园 / 网络 / 图书馆 / 教务 / 生活`）；
  - 去重隐藏重复的「图书馆馆情」「我的体育预约」及 11 项已有原生页的门户入口，修正「水木图书馆」归类至 `图书馆`；清除全部 `[原生]` / `[直达]` / `[免登录]` / `[已有原生页]` 标签与彩虹胶囊噪点，更名「高危业务直达与 93001 公告」为「校内办事与后勤公告」。
- **「我的课程」单页 Master-Detail 工作台化（`4b499d0`）**：
  - 从 `learn` 彻底移除重复的 `课表` 二级 Tab，将低频的 `校历 / 学期时间线` 迁入 Tab 1 课表顶栏，消除冗余二级胶囊栏；
  - `ServicePageHost` 释放工作台全宽；共有学期提至页头去重；宽屏（`>= 920px`）采用左 `320px` 课程列表 + 右全高内联 `作业 / 公告 / 资料 / 讨论`（4 个面板均支持 `embedded: true`），彻底消灭底部留白与反复跳页。
- **「培养方案」与二级功能页高密度重构（`0c2f5a0`）**：
  - 修复培养方案 `ThudoSegmentedBar` 漏传未修学分底轨导致的 100% 满粉条 Bug；课程组与宽屏教务卡片默认展开；培养方案升级为 `>= 960px` 双栏全景看板；
  - 将培养方案、财务中心、校医院顶部冗余外链条分别收拢至右上角 `官方入口` / `财务直达` / `校医院服务` 菜单；全站 25+ 处硬编码 `maxWidth: 1080/1120` 统一放宽至 `1440` 并升级宽屏多列 Bento 网格。
---

## 十二、第四轮全站等宽满行布局均衡改造（59 个生产文件）

为消除桌面端与移动端页面中选项框、筛选胶囊、Tab、下拉框及操作按钮左挤或右缩造成的右侧大面积留白与重心失衡，本轮完成了从公共原语到全部业务页的系统化改造：

1. **公共原语升级（`lib/core/widgets/thudo_forui_primitives.dart`、`thudo_visual_primitives.dart`）**
   - 新增通用 **`ThudoEqualRow`**（含 `_IntrinsicSafeLayout` 兼容 `AlertDialog` 固有尺寸计算）：单控件自动 `width: double.infinity` 占满整行；同行多控件按等宽 `Expanded` 铺满 100% 宽度；超出 `minItemWidth` / `maxColumns` 时均衡分行，末行同样 100% 撑满。
   - **`ThudoFilterPill(expand: true)`** 与 **`ThudoButton(mainAxisSize: MainAxisSize.max)`** 内置 `Flexible` + 单行省略保护；**`ThudoDialog.actions`** 默认升级为 `ThudoEqualRow` 等宽满行操作栏；**`ThudoSelect`** 默认全宽。
2. **全站业务页覆盖（57 个 UI 文件）**
   - **Shell / 首页 / 账号与认证（14 个文件）**：`AccountManagementPanel` 主题与培养阶段 `SegmentedButton`、数据管理与账号操作栏、首页待办筛选与定制弹窗、登录/二步验证/宿舍引导等全部升级为等宽满行。
   - **服务大厅与工作区（15 个文件）**：`ServiceCategoryFilter` 7 分类、`ServiceWorkspacePage` 顶部 Tab、课程 4 Tab、校园卡/成绩/新闻/空闲教室筛选、洗衣房、图书馆座位、雨课堂、邮箱、云盘、选课与云同步弹窗全面等宽铺满。
   - **课表 / 校历 / 网络学堂（8 个文件）**：`ScheduleEditor` 星期/节次/重复/1–18 周次矩阵、`SchoolCalendarPage` 3 项等宽下拉框与里程碑条、学堂公告/作业/文件/讨论/日历筛选与操作栏全部满宽均衡。
   - **信息门户与公共校园（10 个文件）**：`InfoWorkbenchPage`、`InfoPortalDirectoryPage`、`InfoServiceHallPage` 的 `ThudoTabs` 统一改为 `scrollable: false` 等宽铺满；活动/新闻/黄页/电子资源（含 A–Z 字母条与分页条）/校医院药品页筛选与按钮全面等宽。
   - **教务 / 财务 / 体育 / THOS / 学业与生活拓展 / 更新 / 小组件中心（10 个文件）**：所有快捷操作栏、筛选胶囊、分页条、评分芯片、更新弹窗及小组件中心 12 组配置项统一采用 `ThudoEqualRow` / 全宽按钮。

---

## 十三、第五轮去重入口收敛与内部多 Tab 合一页重构（`8c29b0f..75491f4`）

针对页面内部二次导航（多重顶栏 Tab）、重复入口与空态 Tab 留白问题，本轮完成 4 路并发重构并全量回归通过（941/941 测试，`flutter analyze --no-fatal-infos` 0 issues）：

1. **服务大厅去重收敛（`8c29b0f`）**：移除重复的 `校内通知与新闻` 入口；在服务目录隐藏重复的 `水木图书馆`（由 `水木搜索` 统一承载馆藏检索与我的图书馆账户）；确认重复门户 `电话查询` 已过滤；将「应用导航与通讯录」副标题收敛为专注全量 308 项应用导航与全站检索。
2. **图书馆账户 & 选课查询去 Tab（`6b813d9`）**：`DiscoverLibraryAccountDialog` 由 5 Tab 收口为高密度单页（顶部三等宽 KPI 摘要条、仅非空渲染预约/欠费、可折叠历史、标题栏保留轻量「馆藏检索」入口）；`CourseSelectionReadDialog` 在宽屏（`>= 860px`）改为左课程目录 + 右已选/志愿单双栏对照。
3. **信息门户三页整合（`4443a17`）**：`InfoWorkbenchPage` 去顶层 3 Tab 改为单页宽屏双栏工作台（左待办/倒计时/登录安全、右站内消息、底部常用应用网格）；`InfoServiceHallPage` 去重型 `ThudoTabs` 改为统一单页等宽三态筛选列表；`InfoPortalDirectoryPage` 改紧凑等宽三态切换并新增直达 `93001 校内电话查号` 入口。
4. **体育场馆 & THOS 任务去空 Tab（`75491f4`）**：`SportsPage` 移除 2 Tab，宽屏（`>= 960px`）采用左余量 + 右常驻「我的预约/信用分/历史」双栏协同，窄屏顶部采用折叠摘要卡，并修复紧凑列宽下的按钮/标题溢出；`ThosTaskListsPage` 合并为单页非空分类视图（顶部 4 类摘要条带过 0 条分类），`ThosPendingPage` 底部新增一键直达入口且不增加首屏请求。
