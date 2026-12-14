# ThuKit 新能力集成与 WebView 安全边界

本文档基于当前 `lib/` 源码，记录 THUdo 接入最新 `thukit` SDK 的 **53 项原生能力**、对应新增与升级的页面/Tab，以及 **26 项标准高危/审批 WebView-Only 安全边界**。

> 关联文档：[全量页面、子页面与排版布局清册](./pages-and-subpages-inventory.md) · [ThuKit 与 THUdo 当前集成方式](./tsinghua-kit-extraction.md)

---

## 一、ThuKit 53 项新增原生能力总览

| 业务域 | 涉及页面与控制器 | 核心新增能力 |
| :--- | :--- | :--- |
| **信息门户增强（Info Portal）** | `InfoDepartmentPage` 及 5 个升级门户页<br>`thukit_info_portal_controller.dart` | 院系子站主页与收藏管理；新闻 AI 翻译、轮播横幅、单位/子分类筛选与最新动态；活动周视图、附件下载与按日/按月收藏；应用推荐/全校热门/院系热门/点赞列表与搜索历史；服务大厅热搜提示、51 个校内部门筛选与公告；工作台偏好设置、中英文语言切换与常用服务列表 |
| **综合教务与毕业离校（ZHJW / BYLX）** | `AcademicExtraPage`（新增 2 Tab）<br>`lib/features/academic_extra/academic_extra_page.dart` | 10 项原生只读端点：全部已修成绩、学籍基本信息、开放办公时间、四六级准考证信息、专业培养方案、按需隐私门控加载证件照、论文送审状态、论文答辩信息、毕业预申请状态、毕业离校进度 |
| **教室借用（Classrooms）** | `CampusLifeExtraPage`（`教室借用` Tab）<br>`thukit_campus_life_extra_controller.dart` | `client.classrooms.myApplications` 我的教室借用申请记录只读查询 |
| **历史评教（Assessment）** | `CampusLifeExtraPage`（`历史评教` Tab）<br>`thukit_campus_life_extra_controller.dart` | `client.assessment.historyEvaluations` 历史教学评估记录只读查询 |
| **综合财务只读（Bank）** | `FinancePage`（`综合财务` Tab）<br>`thukit_finance_controller.dart` | 7 项 `BankClient` 严格只读查询（学费缴纳信息、绑定银行账号脱敏展示、住宿费信息、助学金/资助查询、研究生收入汇总、医保信息、综合财务概览）+ 缴费流程 WebView-Only 跳转 |
| **就业招聘（Career）** | `ExtraCampusServicesPage` / `PublicCampusServicePage`<br>`CareerJobPostTabsSection` | `client.career.jobPostTabs` 招聘信息分类精选标签页 + `client.career.jobPostDetail` 职位详情弹窗 |
| **校园扩展查询（Campus Extras）** | `PublicCampusServicePage(kind: campusExtras)`<br>`CampusExtrasOverviewSection` | 4 项扩展直读：`offCampusEresources`（校外电子资源）、`regulationsIndex`（规章制度检索）、`teachingBuildingRoomsOverview`（教学楼教室/研讨间概览）、`archiveDestinationOverview`（档案去向查询） |

---

## 二、新增与升级页面详表

### 2.1 信息门户 6 大原生页（`lib/features/info_portal/`）

`ServiceCatalogPage` 的 `_infoPortalEnhancedEntries` 现包含 **6 个**信息门户原生入口：

1. **院系与单位主页（新增）** — `InfoDepartmentPage`（`info_department_page.dart`）
   - 在服务中心作为「院系与单位主页」卡片入口暴露。
   - 支持按单位标签选择或输入部门代码浏览院系子站概览（`departmentInfo`）、轮播横幅（`departmentRotations`）、院系新闻/服务栏目（`departmentColumns`），并支持院系子站收藏与取消收藏（`isDepartmentFavorite` / `addDepartmentFavorite` / `removeDepartmentFavorite`）。
2. **校内通知与新闻（升级）** — `ThuKitNewsPage`（`info_news_page.dart`）
   - 新增「最新动态」视图（`recentNews`）与轮播横幅（`newsBanner`）、发布单位筛选（`newsDepartments`）、子分类筛选（`newsSubcategories`）。
   - 资讯详情弹窗 `ThuKitNewsDetailDialog` 新增 **AI 翻译**（`aiTranslateNews`），并支持点赞状态（`newsIsLike`）、媒体/附件下载（`newsMedia` / `downloadNewsAttachment`）。
3. **活动日程（升级）** — `InfoEventsPage`（`info_events_page.dart`）
   - 新增 **周视图** 日历切换（`eventWeekCalendar`）、活动附件直达（`eventAttachmentUrl`）以及 **按日收藏 / 按月收藏**（`favoriteEventsByDay` / `favoriteEventsByMonth`）与 `.ics` 导出。
4. **应用导航与通讯录（升级）** — `InfoPortalDirectoryPage`（`info_portal_directory_page.dart`）
   - 应用导航新增「为你推荐」（`recommendedApps`）、全校热门（`hotApps`）、院系热门（`deptHotApps`）、我的点赞应用（`selfLikedApps`）与点赞开关（`setPortalAppLike`）。
   - 全站搜索接入搜索历史读取与记录（`portalSearchHistory` / `recordSearchHistory`）。
5. **师生综合服务大厅（升级）** — `InfoServiceHallPage`（`info_service_hall_page.dart`）
   - 新增热搜/搜索提示（`serviceSearchTips`）、全量 **51 个**校内服务部门筛选（`serviceDepartments`）及服务大厅公开公告（`serviceHallNotices`）。
6. **工作台与消息（升级）** — `InfoWorkbenchPage`（`info_workbench_page.dart`）
   - 新增个人偏好设置（`setProfilePreference`）、门户中英文语言切换（`setPortalLanguage`）以及「常用服务」列表展示（`commonServicesList`）。

### 2.2 学业扩展页（`AcademicExtraPage` · 6 个顶部 Tab）

`lib/features/academic_extra/academic_extra_page.dart` 在原有 4 个 Tab（`培养方案`、`体测成绩`、`课程评教`、`课程成绩`）基础上新增 2 个 ZHJW/BYLX 原生 Tab，共覆盖 **10 项** `client.infoPortal` 端点：

- **`学籍与教务`（`_ZhjwAcademicServicesTab`）**：
  - `allCompletedGrades`（全部已修课程成绩）
  - `studentStatusInfo`（学籍基本信息）
  - `openOfficeHours`（开放办公时间）
  - `cetTicketInfo`（四六级准考证信息）
  - `majorTrainingPlan`（专业培养方案）
  - `studentPhotoBytes`（学生证件照）—— **隐私门控按需加载**：默认折叠隐藏且不发起网络请求，仅在用户显式点击查看时才拉取二进制照片数据，避免敏感个人图像被静默展示或缓存泄漏。
- **`论文与毕业`（`_ZhjwThesisGraduationTab`）**：
  - `thesisReviewStatus`（论文送审状态）
  - `thesisDefenseInfo`（论文答辩信息）
  - `graduationPreApplyStatus`（毕业预申请状态）
  - `graduationClearanceStatus`（毕业离校手续进度）

### 2.3 校园生活扩展页（`CampusLifeExtraPage` · 5 个顶部 Tab）

`lib/features/campus_life_extra/campus_life_extra_page.dart` 在原有 3 个 Tab（`教参检索`、`研讨间`、`宿舍订水`）基础上新增 2 个只读 Tab：

- **`教室借用`（`_ClassroomApplicationsTab`）**：通过 `classroomMyApplicationsProvider`（`client.classrooms.myApplications`）展示个人教室借用申请状态与明细。
- **`历史评教`（`_HistoryEvaluationsTab`）**：通过 `assessmentHistoryEvaluationsProvider`（`client.assessment.historyEvaluations`）展示过往学期已完成评教记录。

### 2.4 财务中心（`FinancePage` · 4 个顶部 Tab）

`lib/features/finance/finance_page.dart` 新增第 4 个严格只读 Tab **`综合财务`（`_BankExtendedQueriesTab`）**：

- 接入 `ThuKitBankExtendedGateway` / `ClientBankExtendedGateway` 封装的 **7 项 `BankClient` 只读查询**：
  1. `tuitionPaymentInfo`（学费缴纳信息）
  2. `bankAccountInfo`（绑定银行账号信息）
  3. `dormFeeInfo`（住宿费信息）
  4. `stipendAidQuery`（助学金与资助查询）
  5. `graduateIncomeSummary`（研究生收入汇总）
  6. `medicalInsuranceInfo`（校医院医保信息）
  7. `financeComprehensiveSummary`（综合财务概览）
- **隐私与资金安全策略**：
  - 银行卡/账号经 `maskSensitiveBankAccount` 脱敏展示，不呈现完整卡号。
  - 页面顶部与各缴费卡片明确声明「只读财务查询 · 缴费请跳转官方安全页面」，不包含任何原生扣款、转账或改卡逻辑；所有缴费动作统一路由至 `CampusWebViewRegistry.flowTuitionAndDormPayment` 与 `CampusWebViewRegistry.flowElectronicFeeHall` 的免登录 WebView。

### 2.5 公共校园扩展服务（`ExtraCampusServicesPage` / `PublicCampusServicePage`）

- **就业招聘分类（`PublicCampusServiceKind.career`）**：内置 `CareerJobPostTabsSection`，通过 `client.career.jobPostTabs` 展示分类招聘精选，点击职位调用 `client.career.jobPostDetail` 打开详情弹窗。
- **校园扩展查询（`PublicCampusServiceKind.campusExtras`）**：已在 `ServiceCatalogPage` 的 `_publicCampusEntries` 中接入为「校园扩展查询」独立入口，由 `CampusExtrasOverviewSection` 聚合展示校外电子资源导航、清华大学规章制度检索、教学楼研讨间/教室概览与档案去向查询。

---

## 三、26 项标准 WebView-Only 高危与审批流程及安全边界

`CampusWebViewHubPage`（`lib/features/public_campus/campus_webview_hub_page.dart`）与 `CampusWebViewRegistry`（`lib/core/webview/campus_webview_registry.dart`）统一承接 `CampusWebViewCatalog` 提供的 **26 项**标准高危与审批流程，并提供 **关键词实时搜索**、**业务域分类筛选胶囊** 以及 `93001` 后勤快捷链接与公共公告。

### 安全边界原则（Strictly WebView-Only）

以下高风险或强审批类操作在 THUdo 客户端**严禁提供原生写接口**，一律通过内置免登录 `AuthenticatedWebViewPage` 在官方页面内完成人工确认与提交：
- **资金支付与学费/住宿费结账**：宿舍电费充值、校园卡扫码充值、体育场馆在线支付、学费与住宿费缴纳、电子收费大厅、学费票据门户。
- **校园卡与账号敏感变更**：校园卡写入/充值、统一身份密码修改、ITS 信息化用户服务。
- **安保报备与户籍证明**：临时访客入校报备、亲友访客报备、户籍服务、个人数据档案。
- **学籍/学位与官方审批流**：学位申请、就业手续办理、校医院挂号与报销、后勤报修/餐饮/住宿预订、学习咨询/工作坊/教学楼研讨间预约、校园投诉建议。

### 全部 26 项标准流程清单（`CampusWebViewRegistry.allCanonicalFlowKeys`）

| 业务域 | 流程常量 / Canonical Key | 说明 |
| :--- | :--- | :--- |
| **缴费与财务（6 项）** | `electricity_recharge` | 宿舍电费购电 / 充值 |
| | `campus_card_qr_topup` | 校园卡扫码充值与综合服务 |
| | `sports_online_payment` | 体育场馆在线支付 |
| | `tuition_and_dorm_payment` | 学费与住宿费网上交费 |
| | `electronic_fee_hall` | 电子收费大厅 |
| | `tuition_invoice_portal` | 学费电子票据门户 |
| **医疗与健康（3 项）** | `hospital_registration` | 校医院网上挂号 |
| | `hospital_reimbursement` | 校医院医疗保险与报销 |
| | `health_checkup_report` | 体检报告查询 |
| **后勤 93001 与校园诉求（4 项）** | `logistics_93001_repair` | 93001 网上报修 |
| | `logistics_93001_dining` | 93001 餐饮服务 |
| | `logistics_93001_hotel_booking` | 93001 校内住宿/招待所预订 |
| | `campus_complaint_portal` | 校园投诉与建议平台 |
| **安保、户籍与个人档案（5 项）** | `visitor_temporary_report` | 临时访客入校报备 |
| | `visitor_relatives_report` | 亲友访客入校报备 |
| | `hukou_service` | 户籍业务办理 |
| | `personal_data_archive` | 个人数据档案服务 |
| | `archive_destination_query` | 档案去向查询 |
| **账号与 IT 服务（2 项）** | `account_password_change` | 统一身份认证密码修改 |
| | `its_user_service` | 信息化用户服务（ITS） |
| **学习支持、规章与毕业就业（6 项）** | `learning_consult_booking` | 学习发展咨询预约 |
| | `learning_workshop_booking` | 学习工作坊预约 |
| | `teaching_building_study_room` | 教学楼研讨间/自习室预约 |
| | `campus_regulations_search` | 校园规章制度检索 |
| | `career_procedures` | 就业手续办理 |
| | `degree_application` | 学位申请与审核 |
