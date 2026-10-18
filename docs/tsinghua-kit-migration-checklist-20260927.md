# Shuimuli → TsinghuaKit 迁移清单与阶段记录（2026-09-27）

> 2026-10-03 更新：Shuimuli 已改为同级 `../TsinghuaKit` 的 path 依赖，校园 App 桥直接编译当前 engine 源文件，与 backend check 同源。独立账号管理已经接入现有校园 Runtime。本文下方的固定版本与未接入账号管理描述属于此前迁移记录；完整 `Client` 页面切换仍未完成。当前构建方式以 [集成说明](tsinghua-kit-extraction.md) 为准。

状态：**生产路由尚未切换**。旧 `CampusRuntime`/FRB 仍是唯一执行真实账号请求的路径；本文档记录 App 侧已准备、离线可验证的新组件，以及每个旧 gateway 类别的去向。SDK 概览接口（`0.2.0-alpha.1`）当前锁定在 public revision `1748bad98f122a348a8e55b90e8d0bb8484692b4`（`origin/main`，2026-09-30 图书馆插座开关）；此前记录的 `473a8fed7ef1227d538512f59c66bcb870126e53` 已被后续域取代。

## 本轮新增（App 侧，离线、不产生真实账号请求）

| 文件 | 职责 | 验证 |
| --- | --- | --- |
| `lib/data/tsinghua_kit_failure.dart` | SDK 结构化错误的 App 投影（service/code/retryAfter/diagnosticId），以及仅基于稳定 `service`/`code` 的中文文案映射；不渲染任何原始异常文本 | 新增单测 |
| `lib/data/tsinghua_kit_auth_gateway.dart` | 双 Auth 域 + 登录学段建议的窄接口；`ClientAuthGateway` 包装单一 app-scope Client，仅将 `TsinghuaKitException` 转为 `TsinghuaKitFailure` | 由 controller 测试覆盖 |
| `lib/state/tsinghua_kit_auth_controller.dart` | 新认证 controller：Identity 登录/二次认证/显式恢复验证/分域退出；SelfService 图片验证码流程（不自动提交、每次显式选择保存）；`suggestLoginStage` 透传 | 新增单测 |
| `lib/data/tsinghua_kit_service_hall_read.dart` | Service Hall 窄读取接口（待办/目录/四类列表/阶段详情）+ `ClientServiceHallRead`；`ReadResult` 展示辅助（complete/fromCache） | 由 controller 测试与映射单测覆盖 |
| `lib/state/tsinghua_kit_thos_controller.dart` | 待办、服务目录、四种任务列表（completed/drafts/copies/phases）的 Riverpod 控制器；初始 `preferFreshCache`、显式刷新 `refresh`；阶段详情保留 `ServiceHallPhaseReference` 透传 | 新增单测 |
| `lib/data/tsinghua_kit_read.dart` | 各域共用的 `ReadResult` 展示辅助（`isComplete`/`fromCache`）；来源/新鲜度语义仍由 Rust 决定 | 单测 |
| `lib/data/tsinghua_kit_registrar_read.dart` | Registrar/Calendar 窄读取接口（成绩/学期课表/考试/学习学期/校历图片）+ `ClientRegistrarRead`；成绩等注册域当前无读取策略参数，缓存策略留在 Rust | 由 controller 测试覆盖 |
| `lib/state/tsinghua_kit_registrar_controller.dart` | 成绩/课表/考试/学习学期四个控制器；校历图片按用户显式选择的年份/学期/语言一次性读取 | 新增单测 |
| `lib/data/tsinghua_kit_news_read.dart` | INFO 新闻窄读取接口（目录/分页列表/搜索/详情/收藏/订阅/订阅分页）+ `ClientNewsRead`；详情只接受当前 Client 产生的 `NewsArticleReference` | 由 controller 测试覆盖 |
| `lib/state/tsinghua_kit_news_controller.dart` | 默认信息流控制器（初始 `preferFreshCache`、刷新 `refresh`）；筛选/搜索/详情/收藏/订阅为同一 seam 上的即取即用流程 | 新增单测 |
| `lib/data/tsinghua_kit_learn_read.dart` | Learn 窄读取接口（课程目录/公告/作业/作业详情/资料/资料分类/讨论/另存文件）+ `ClientLearnRead`；课程、作业、文件后续读取只接受对应最新列表产生的引用，另存只写入用户显式目标路径 | 由 controller 测试覆盖 |
| `lib/state/tsinghua_kit_learn_controller.dart` | 课程目录控制器（初始读取 + 显式刷新；刷新后课程引用需重选） | 新增单测 |
| `lib/data/tsinghua_kit_campus_card_read.dart` | 校园卡窄读取接口（账户/≤31 天交易窗口/一次性目标密码交互）+ `ClientCampusCardRead`；目标密码不是第三个 Auth 账号 | 由 controller 测试覆盖 |
| `lib/data/tsinghua_kit_electricity_read.dart` | 宿舍电费窄读取接口（余额/缴费历史）+ `ClientElectricityRead`；保留来源单位/尺度不确定与 `isEmpty` 证据 | 由 controller 测试覆盖 |
| `lib/state/tsinghua_kit_campus_card_controller.dart` | 账户控制器 + 交易窗口/目标密码一次性交互透传 | 新增单测 |
| `lib/state/tsinghua_kit_electricity_controller.dart` | 余额与缴费历史两个控制器 | 新增单测 |
| `lib/data/tsinghua_kit_library_read.dart` | 图书馆窄读取接口（目录/楼层/日分区/开放时段/座位/插座）+ `ClientLibraryRead`；后续选择器全部为不可伪造引用 | 由 controller 测试覆盖 |
| `lib/data/tsinghua_kit_library_reservation_read.dart`（**待建**） | 图书馆预约记录与三个一次性写（座位预约 / 取消 / 插座开关）的窄接口 | 尚无：SDK 已有该能力，App 侧只补错误文案，接入前不得先暴露半成品入口 |
| `lib/data/tsinghua_kit_classrooms_read.dart` | 教室窄读取接口（楼栋目录/每周矩阵）+ `ClientClassroomsRead` | 由 controller 测试覆盖 |
| `lib/data/tsinghua_kit_network_gateway.dart` | 本机网络资料与 TUNet 门户的窄接口（观察/资料 CRUD/显式连接与断开）+ `ClientNetworkGateway`；EAP 资料不用于门户，门户结果不推断 EAP 状态 | 由 controller 测试覆盖 |
| `lib/state/tsinghua_kit_library_controller.dart` | 目录控制器 + 下游链路方法（引用透传） | 新增单测 |
| `lib/state/tsinghua_kit_classrooms_controller.dart` | 楼栋控制器 + 周矩阵方法 | 新增单测 |
| `lib/state/tsinghua_kit_network_controller.dart` | 资料列表控制器（变更后刷新）+ 门户观察/显式连接断开 | 新增单测 |

以上组件均从 `tsinghuaKitClientProvider`（app-scope、非 autoDispose）取得同一个 Client，但**尚未接入生产路由**；旧 provider 在切换前仍独占真实请求。

## 优先域去向

### Identity / 二次认证

| 旧入口 | SDK 对应 | 新 App 组件 | 状态 |
| --- | --- | --- | --- |
| `status` | `client.auth.status()` | `TsinghuaKitAuthGateway.status` | 已组件化 |
| `login` | `client.auth.identity.login(...)` | `loginIdentity` + controller | 已组件化（学段由调用方显式选择） |
| `sendSecondFactorCode` / `completeSecondFactor` | `identity.sendCode` / `submitCode` | controller；未知方式在本地拒绝 | 已组件化 |
| `reconcileSession` / `hydrateLocalSession` | `identity.revalidateRestoredSession()` | controller 显式动作 | 采用“仅显式重新验证”体验；不按异常字符串安排自动重登 |
| `logout` | `identity.logout()` / `auth.logoutAll()` / `selfService.logout()` | controller 分域退出 | 已组件化 |
| `inferAcademicStage` | `TsinghuaKit.suggestLoginStage` | `suggestLoginStage` 透传 | 已组件化 |

### 独立 SelfService（网络自助）图片验证码

| 旧入口 | SDK 对应 | 新 App 组件 | 状态 |
| --- | --- | --- | --- |
| `startUseregLogin` | `auth.selfService.startLogin(...)` | `startSelfServiceLogin` | 已组件化；`rememberCredentials` 每次显式选择，默认否 |
| `refreshUseregCaptcha` | `auth.selfService.refreshCaptcha()` | `refreshSelfServiceCaptcha` | 已组件化；不重提密码 |
| `completeUseregLogin` | `auth.selfService.submitCaptcha(...)` | `submitSelfServiceCaptcha` | 已组件化；一次性、不自动重放 |
| `useregLoginPhase` / `cancelUseregLogin` | `phase()` / `cancelLogin()` | 同名包装 | 已组件化 |
| （新增能力） | `startSavedLogin` / `forgetSavedCredentials` | `startSavedSelfServiceLogin` / `forgetSavedSelfServiceCredentials` | 已组件化；saved login 仍需人工验证码 |

### 网上服务大厅“待我处理”与阶段详情

| 旧入口 | SDK 对应 | 新 App 组件 | 状态 |
| --- | --- | --- | --- |
| `loadThosPending` | `serviceHall.pending(policy:)` | `tsinghuaKitThosPendingProvider` | 已组件化（首页计数单独保留） |
| `loadThosServices` | `serviceHall.services(policy:)` | `tsinghuaKitThosServicesProvider` | 已组件化 |
| `loadThosTaskList` | `serviceHall.tasks(view:, policy:)` | 四个按 kind 的 provider；`unread` ⇒ SDK `copies` | 已组件化 |
| `loadThosPhaseSteps` | `serviceHall.phaseDetails(reference:, policy:)` | `TsinghuaKitThosTaskListController.loadPhaseDetails` | 已组件化；引用仅来自当前 Client 的阶段列表，刷新后重取 |

## 其余域（下一步，SDK facade 已在矩阵文档中对应）

- **Registrar / Calendar / News**：读取 seam 与控制器已组件化（成绩/课表/考试/学习学期/校历图片/信息流）；News 的详情/搜索/收藏/订阅仍待接入页面，详情只接受当前页产生的 `NewsArticleReference`。
- **Learn**：课程目录 seam/控制器已组件化；公告/作业/资料/讨论与 `saveFile` 已进入同一窄接口，页面接入时只传递最新列表的引用与用户选定路径。
- **Library / Classrooms**：读取 seam 与控制器已组件化（后续选择器全部经 SDK 的不可伪造引用）。图书馆的**预约记录与两个一次性写**已于 2026-09-29 进入 SDK（见下方域行），App 侧尚未接入。
- **Portal / EAP**：本机网络资料与门户观察/显式连接断开的 seam 已组件化；Tsinghua Secure 系统 EAP 状态仍由 OS 适配器另行观察，门户结果不得推断 Wi-Fi 状态；显式门户连接/断开的线上验证仍需用户在真机操作。
- **Program / PhysicalExam / Assessment（2026-09-29 新增 SDK 域）**：SDK 侧已发布培养方案完成情况、体测成绩、教学评估问卷列表（以及后续的表单读取与提交——本仓库当前 SDK pin 的域）三个只读域；App 侧本批只补了错误文案映射（`program` / `physical_exam` / `assessment` 三个服务回退，以及 `assessment:not_available` 的专有文案），读取 seam 与页面接入尚未开始。评估提交是本轮 SDK 唯一的写操作，App 侧尚无任何 seam、页面或文案行。
- **Invoice（2026-09-29 新增 SDK 域）**：SDK 侧已发布电子发票列表与报销凭证 PDF 两个只读入口；App 侧尚未接入，也没有对应文案行（`invoice` 服务回退未添加）。接入时注意下方两条投影规则。
- **Bank / GraduateIncome（2026-09-29 新增 SDK 域）**：SDK 侧已发布银行代发到款（`yhdfcx` 与 `yhdfcx_jjh` 两个账本）与研究生收入对账单两个只读入口；App 侧尚未接入，也没有 `bank_payment` / `graduate_income` 服务回退文案行。接入时注意下方投影规则。
- **CourseScore（2026-09-29 新增 SDK 域）**：SDK 侧已发布按课程号查询单门课程成绩一个只读入口（`client.courseScore().lookup(courseId:)`），复用网上服务大厅（thos）已有的映射与一次性 handoff，因此没有新增主机或映射。App 侧尚未接入，也没有 `course_score` 服务回退文案行。接入时注意下方投影规则。
- **Laundry / Water（2026-09-29 新增 SDK 域，无校园账号绑定）**：SDK 侧已发布宿舍洗衣机状态（`client.laundry().buildings(provider:)` / `rooms(provider:buildingId:)`，三家厂商）与清紫源泉订水户查询（`client.water().user(deliveryId:)`）两个**只读**入口。它们与上面所有域的关键差别是**不需要登录**：请求由 Rust 用独立的 Cookie-free 传输层发出（仍在统一请求门禁与 POST 独占派发内），既不识别也不发送校园凭据，因此 App 不得把这两个入口放在登录门禁之后，也不得把它们的数据与账号数据混在一张列表里。App 侧尚未接入，也没有 `laundry` / `water` 服务回退文案行。接入时注意下方投影规则。

- **Sports（2026-09-29 新增 SDK 域；2026-09-30 补写入半）**：SDK 侧已发布体育场馆资源（`client.sports().resources(gymId:itemId:date:)`，限额 + 已配置手机号 + 当日时段表）、本人预约记录（`client.sports().records()`，未支付与已支付两张表）两个只读入口，以及三个**一次性写/读**——订单表单自己的图片验证码（`client.sports().captcha()`）、下单（`client.sports().makeOrder(slot:captcha:)`）与退订（`client.sports().cancelReservation(reservation:)`）。三条写路由都落在**既有** INFO/WebVPN 漫游握手与**既有** `50.tsinghua.edu.cn` 映射上，因此没有新增 selector、映射、主机、服务或认证方式，写半与只读半共用同一份会话；**资金结算刻意不可达**（见下方投影规则）。App 侧尚未接入，也没有 `sports` 服务回退文案行。接入时注意下方投影规则。
- **News writes（2026-09-29 新增 SDK 写操作）**：SDK 在**既有**新闻域上补了四个**一次性写**——收藏条目增/删（`client.news().addFavorite(reference:)` / `removeFavorite(reference:)`）与订阅规则增/删（`client.news().addSubscription(channel:source:keyword:)` / `removeSubscription(reference:)`），复用既有 INFO 映射与 `Service::News`，没有新增 selector、映射、主机或服务。App 侧尚无 seam、页面或调用点：`lib/data/tsinghua_kit_news_read.dart` 仍只有读，`lib/data/tsinghua_kit_failure.dart` 本批补了三条文案行（`news:outcome_unconfirmed`、`news:context_mismatch`、`news:invalid_input`）。接入时注意下方投影规则。
- **LibraryRoom（2026-09-30 新增 SDK 只读域）**：SDK 侧已发布研读间的房间目录（`client.libraryRoom().catalog()`）与本人预约（`client.libraryRoom().records(begin:end:)`）两个只读入口，落在**新的**固定 WebVPN 映射（`f3f643d2…`，主机 `cab.lib.tsinghua.edu.cn`，方案 `https`）上，但仍在既有 INFO/WebVPN 会话内，服务是早已存在的 `library_room`，因此没有新增登录方式也没有新增认证域。它与馆藏教参的关键差别是**没有那种“再登录一次就好”的恢复路径**：参考实现的 `cab` 策略是一次校园身份登录，且提交的登录应用 id 由 `/ic-web/auth/address` 的响应决定，本引擎刻意不实现，策略名只作文档常量、参考的 `userInfo` 探针也从未被请求。App 侧尚未接入，也没有 `library_room` 服务回退文案行。接入时注意下方投影规则。
- **Library reservations（2026-09-30 新增 SDK 写操作）**：SDK 在**既有**图书馆域上补了预约记录读与两个**一次性写**——座位预约（`client.library().reserve(window:seat:)`）与取消预约（`client.library().cancel(reference:)`），加上产生取消引用的预约记录读（`client.library().reservations()`）。三条路由都落在既有 seat.lib 映射与既有 `Service::Library` 上，没有新增 selector、映射、主机或服务；预约所需的 `access_token` 由 Rust 内部从 `/home/web/f_second` 取用并留在引擎内，**不进**任何 DTO。App 侧尚无 seam、页面或调用点：`lib/data/tsinghua_kit_library_read.dart` 仍只有目录到插座一路读，`lib/data/tsinghua_kit_failure.dart` 本批补了五条文案行（`library:outcome_unconfirmed`、`context_mismatch`、`not_available`、`invalid_input`、`unsupported`；`session_expired` 与 `network_unavailable` 刻意**不加**行，以免把共享表里已经正确的措辞改写成图书馆专用说法）。接入时注意下方投影规则。
- **Library socket switch（2026-09-30 新增 SDK 写操作）**：SDK 在**既有**图书馆域上补了插座开关这一个**一次性写**——`client.library().setSocketState(availability:seat:available:)`。它落在独立托管的校园 App 源（`app.cs.tsinghua.edu.cn/api/socket`）上，请求体只有 `seatId` 与 `isavailable` 两个 JSON 字段，**不带**预约令牌、也不带账号 id，因此它不是第三个 `LibraryWriteOperation`，而是独立的一套计划/适配器类型；服务仍是既有的 `Service::Library`，没有新增 selector、映射、主机或服务。它用的引用就是座位预约那一对（分区来自座位读、座位来自同一路读），不引入任何新引用类型，并且**不消费**座位引用——插座读正是以该引用为键的。App 侧尚无 seam、页面或调用点；`lib/data/tsinghua_kit_failure.dart` 本批只调整了两条既有图书馆文案的措辞（见下方投影规则）。
- **Campus card writes（2026-09-30 新增 SDK 写操作）**：SDK 在**既有**校园卡域上补了五个**一次性写**——挂失（`client.campusCard().reportLoss(transactionPassword:)`）、解挂（`cancelLoss(transactionPassword:)`）、交易密码修改（`changeTransactionPassword(oldPassword:newPassword:)`）、限额修改（`modifySpendingLimit(transactionPassword:maxconsamtCents:maxconstolamtCents:)`）与圈存充值（`topUpFromBank(amountCents:)`）。五条路由全部落在既有的 `card.tsinghua.edu.cn` 与既有 `Service::CampusCard` 上，全部 `POST` + JSON、**没有任何 CSRF 字段**，因此没有新增 selector、映射、主机或服务，也没有新增认证方式——写半与只读半共用同一份 card SSO 会话。App 侧尚无 seam、页面或调用点：`lib/data/tsinghua_kit_campus_card_read.dart` 仍只有读，`lib/data/tsinghua_kit_failure.dart` 本批**未添加**任何 `campus_card` 文案行。接入时注意下方投影规则。
- **Dorm password reset（2026-09-30 新增 SDK 写操作）**：SDK 在**既有**宿舍电费域上补了一个**一次性写**——`client.electricity().resetHomePassword(newPassword:)`。它落在既有 `Service::Dorm` 与**既有电费映射根**上（参考库自己的改密 URL 与电费读取 URL 是同一前缀映射 token 的不同路径），因此没有新增 selector、映射、主机、服务或认证方式：它复用读半已经证明过的那条电费会话，不新建 Cookie jar、不新建 Runtime。参考实现给这条路由登记的 `"id"` 恢复策略是一次**校园身份登录**（会把账号口令 POST 到 `id.tsinghua.edu.cn`），本引擎刻意不实现，那个应用 id 只作文档常量、**没有**登记为漫游 selector，因此这个域**没有**“另开一次登录就能恢复”的路径。这条路由的响应**从未被任何客户端观测过**（参考实现丢弃返回值），所以 SDK 里**没有**“被拒绝”这个结果：任何缺少肯定证据的回答都是 `outcome_unconfirmed`，而**不是**“没改成”；会话未建立则在发请求之前报 `session_required`（不是未确认）。App 侧尚无 seam、页面或调用点：`lib/data/tsinghua_kit_failure.dart` 本批**未添加**任何 `dorm` 文案行。接入时注意下方投影规则。

### 体育场馆（sports）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 场馆参数 | `gymId` / `itemId` 必须是纯数字串，`date` 必须是真实的 `YYYY-MM-DD` | 三个值都在**发请求之前**由 Rust 校验，非法值以 `invalid_input` 返回且**零请求**；App 不要自己拼接或格式化日期后再送 |
| 时段表来源 | 服务把时段表放在**内联脚本**里（`resourceArray.push` / `addCost` / `markResStatus`） | 解析器只读语句实参、绝不求值也不执行脚本；App 不要试图在 Dart 侧重解析 HTML 或脚本，也不要把整页文本当数据 |
| 令牌字段 | `resHash`、记录行的 `bookId` / `payId` 是单用途令牌 | 桥接层 `Debug` 只留下标志位；App 不得写进日志、不得当作用户可见文案、不得持久化后跨会话复用 |
| 手机号 | `SportsResources.phone` 是账号自己配置的号码 | 个人数据，`Debug` 只打 `phonePresent`；App 不要展示在非本人可见的位置，也不要上报到任何统计 |
| 金额字段 | `cost` 与记录行的 `price` 是服务原样文本，**没有单位证据** | 与银行到款/发票的精确整数分域**不同**：不得乘以任何系数、不得格式化成 `¥`，只能原样展示或不展示 |
| 一次读取的请求数 | 资源读一次发出**三次**有界派发（限额页、时段页、手机号页） | 全部经统一请求门禁；App 不要为提速并行重复调用，也不要另建缓存层——时段状态按分钟变化，缓存下来的空位会显示成可订 |
| 两张记录表 | 未支付在前、已支付在后，每行带自己的 `method` 文本 | 按 `method` 分区展示，不要靠位置猜；`method` 文本是服务自己的措辞 |
| 空场馆与坏页面 | 页面结构证明没有时段 ⇒ 合法的空列表；页面读不出来 ⇒ 报错 | 两者不得混同：App 不能把异常渲染成「该时段没有场地可用」 |
| 下单与退订的句柄 | 只能由本 Client **最近一次**读发出的 `SportsResource.bookable` / `SportsReservationRecord.withdrawable` 发起 | 句柄背后的场馆号、项目号、日期、费用与 `resHash` 都由 Rust 从同一次读补齐，App 传任何标识都不会被接受；不得持久化、不得跨 Client 复用、换一次读即失效 |
| 恰好发一次 | 下单与退订都是**单次派发**，句柄在派发前被消耗 | `outcome_unconfirmed` = **已经发出去了，效果未知**，再发一次就是重放（可能已经订上一场）；App 必须按「请勿重复提交」渲染并重新读 `records()` 定论，绝不自动重试、绝不自动重登后重发 |
| 拒绝与未知是两码事 | 场馆**印了自己措辞的**拒绝 ⇒ `authentication_rejected`（定论：什么都没订上）；读不出措辞的回答 ⇒ `outcome_unconfirmed` | 不要把两者合并成一个「失败」；退订路由的拒绝措辞**从未被任何客户端观测过**，所以退订**没有**「被拒绝」这个结果 |
| 验证码 | `captcha()` 是普通读、可重复；`makeOrder` 的验证码是**人自己看图的转写** | Rust 不代填、不猜测、不重取、不重试；每次下单尝试都要让用户重新看一张图（图片验证码一次性），App 不要缓存上一张图对应的码 |
| 联系电话 | **不是** App 的参数 | 下单体里的号码是场馆自己为该账号登记的号码（Rust 从最近一次读取回）；App 既不能传号码也不能让场馆去联系第三方；账号未登记号码时 `makeOrder` 在**发请求之前**以明确错误拒绝 |
| 支付 | **在本层不可达**：没有方法、没有类型 | 资金结算（映射 `f6f60c93…`、主机 `fa-online.tsinghua.edu.cn`、`/pay/payAction.do`、`/zjjsfw/zjjs/check.do`、`/zjjsfw/zjjs/webPay.do`）只作**文档常量**记录，**没有**登记为漫游 selector；下单**不等于**付款，App 不得提示「已支付」，也不得试图拼支付端点 |
| 金额上界 | `SPORTS_MAX_SINGLE_PAYMENT_COST == 42` 是**本 SDK 自己的**本地边界 | 它来自观察到的客户端自己的常量，**不是**场馆的限额证据；`cost` / `price` 仍是服务原样文本、没有单位证据 |
| 写操作文案 | `sports` 服务回退**尚未添加** | 接入时除读的五个共享码外，必须为 `outcome_unconfirmed` 与 `authentication_rejected` 各备专有文案（前者「请勿重复提交」，后者「输入或时段有问题，可改正后重送」），不要把两者写成同一句 |
| 线上状态 | 体育场馆域的**线上可用性未验证** | 需要另行真实只读验收；在此之前不得把 fixture 或空结果当成线上证据 |
| 错误文案 | `sports` 服务回退**尚未添加** | 接入时按 `invalid_input` / `network_unavailable` / `service_unavailable` / `redirect_refused` / `invalid_response` 五个共享码映射，不要为它新造一套 |

### 校园卡写操作（campus_card writes）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 一次结果的两类含义 | `authentication_rejected` = 服务明确拒绝，**什么都没变**，输入不对；`outcome_unconfirmed` = **已经发出去了，效果未知** | 两个**不同的错误码**，App 不需要读任何文案就能区分；前者可以在同一处改正后重送，后者**绝不能重送**，只能重新读 `client.campusCard().account()` 看卡的真实状态 |
| 绝不自动重试 | 结果未确认时**不许**重试、不许自动重登后重发 | 一次卡状态变更的回答丢失后再发一次就是**重放**（可能挂失两次、转账两次）；这是校园卡写与本 SDK 里座位预约**读**的刻意差别 |
| 交易密码 | 是卡自己的服务密码（6 位），**不是**账号密码、也不是 card SSO 密码 | Rust 侧 `CampusCardSecret` 构造时拒绝空/纯空白/超长/控制字符且**不做 trim**，`Debug` 只打印长度，用后 `zeroize`；App 不得缓存、不得写日志、不得放进任何 DTO 或崩溃上报 |
| 两个限额参数 | 命名就是**线字段**（`maxconsamtCents` / `maxconstolamtCents`），**没有**"日/单次"含义 | 服务自己的客户端在读半与写半把这两个字段配对**相反**，没有第三份证据能判定谁被转置；App 界面上必须按线字段呈现或明确标注不确定，不得自行断定哪个是日限额 |
| 卡号 | **不是参数**，由 Rust 用已证明的会话重读账户取得 | 该次账户响应还会按会话账号重新校验一遍，账号不符即拒且**零请求**；App 不得传入卡号或试图拼 `cardid` |
| 金额边界 | 圈存 10..200 元（`minTopUpCents` / `maxTopUpCents`，服务自己的输入规则）；限额上界 `maxLimitCents` 是本 SDK **自己的**上界（服务未观测到） | 三个值都在**任何请求存在之前**生效，越界即 `invalid_input` 且**零请求**；App 不要自己放宽或另设上界 |
| 支付码 | **不存在**：本层没有任何调用能产出支付码 | 卡的另一充值入口返回一次性支付链接，参考实现还要求先过 `app.cs.tsinghua.edu.cn` 的版本探针（本仓库刻意不实现的 App 专属后端），因此那条路由只作**文档常量**记录、不是操作；App 不要试图拼端点 |
| 线上状态 | 五条路由的**线上可用性未验证** | 按本仓库约定，挂失/解挂/改密/改限额/转账**一律不进入只读验收**，也未对任何真实账号发起；在此之前不得用 fixture 或空结果冒充线上证据 |
| 错误文案 | `campus_card` 服务回退**本批未添加** | 接入时按 `session_required` / `session_expired` / `invalid_input` / `authentication_rejected` / `context_mismatch` / `not_available` / `network_unavailable` / `service_unavailable` / `invalid_response` 映射到共享码，不要为它新造一套；`outcome_unconfirmed` 必须有专有文案（"请勿重复提交，可刷新查看卡状态"） |

### 课程成绩（course_score）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 学号 `XH` | **不出现在 Dart 侧任何位置** | 服务端查询同时需要学号，但它由 Rust 从已证明的账号内部派生，既不是参数也不是结果字段；App 不得试图传入、缓存或自行拼接 |
| 读取语义 | 每次调用都是**实时读取**，不缓存 | 成绩可能被教务修订，一次结果不是长期定论；UI 需要刷新时直接再调一次，不要另建本地缓存层 |
| `empty` | 服务在课程名/成绩列什么都没印时 `empty == true` | 这是服务对该账号该课程的**有效答案**，不是失败；但字段存在却无法解析（学分不是数字、字段类型不对）会抛 `TsinghuaKitException`，App 不能把异常也渲染成“没有成绩” |
| 学分 `credit` | Dart 侧是 `double?` | `null` 表示服务在那一列什么都没印，**不等于 0 学分**；渲染成空而不是 `0` |
| 课程号 | 在**发请求之前**校验（ASCII 字母数字加 `-`/`_`，长度有界） | 非法值直接失败（`invalid_input`），不会变成服务端查询；App 不要在调用前自作正则后仍把原文送进去 |
| 无结果与错误 | `course_score_response` ⇒ `invalid_response`，`course_score_auth_required` ⇒ `session_expired` | 后者是**会话级**问题（绑定的账号不是学生身份或会话失效），不是参数问题；App 应引导重新登录而不是改课程号 |

### 洗衣（laundry）与订水（water）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 登录门禁 | **不加**：这两个域没有校园账号绑定 | 请求由 Rust 用独立的 Cookie-free 传输层发出，不带也不认校园凭据；把入口放在“未登录”后面是凭空造出一个不存在的绑定，也会让没登录的学生看不到洗衣机 |
| 当前接入 | Shuimuli 已提供独立洗衣只读页、登录页入口和已登录首页卡片 | 默认洗衣楼栋按设备保存；宿舍楼、楼层和房间按登录账号保存在本机。订水仍未接入；本轮只是更新 App 接入记录，没有重新做线上验收 |
| 数据归属 | 不得与账号数据混排或标注为“我的” | 返回的是第三方厂商的公开快照，不是该账号的记录；订水记录里的姓名地址是**该房间**的登记信息，由用户自己输入的订水编号查出 |
| 缓存 | **不缓存、不持久化** | 厂商自己的快照时间（`fetchedAt`）原样上报，设备状态按分钟变化；App 需要刷新时直接再调一次，不要建本地缓存层，也不要把上一次的 `fetchedAt` 当成当前时间 |
| 部分读取 | 海乐 `failedCategories` 非空 ⇒ 按“读了一半”渲染 | 这是厂商按分类分别应答后某几类失败；非空列表必须显式提示缺失，不得当完整房间列表展示 |
| 楼栋引用 | `LaundryBuilding.id` 只在同一 `provider` 下有意义 | `rooms()` 必须把 `buildings()` 给的那个 `provider` 一起送回去；跨厂商复用 id 会得到厂商侧的“未知楼栋”而不是别人的数据 |
| 机器状态 | `LaundryStatus` 六个值是解析器能产生的**闭集** | 厂商文案无法识别时报 `error`（不是 `unknown`）——一台停止上报可识别状态的机器正是学生需要看到的；`unknown` 只在厂商自己给出无法归类但明确的状态码时出现 |
| 下单 | **不存在**：不要试图拼端点 | 订水厂商真实的下单端点会把水送到门口，SDK 侧**根本没有建模**（模块里不存在该路径常量）；洗衣侧同样只有楼栋与状态读取 |
| 明文 HTTP | 订水厂商是明文部署（该校部署没有 TLS 监听） | 只发送订水编号、响应不是厂商自己的 JSON 信封就拒绝、整次交换不写入任何持久记录；App 不要把它显示为“安全连接”，也不要在请求里附加任何额外信息 |
| 线上状态 | 2026-09-30 的既有记录显示 `laundry_buildings` 与 `laundry_rooms` 两项定向只读验收通过；其他洗衣厂商场景与订水仍未验证 | 本轮没有重新做线上验收；不能把这两项的历史证据外推到其他厂商或订水，也不得把 fixture 或空结果当成线上证据 |
| 错误文案 | `laundry` / `water` 服务回退**尚未添加** | 接入时按 `invalid_input` / `network_unavailable` / `service_unavailable` / `redirect_refused` / `invalid_response` 五个共享码映射，不要为它们新造一套 |

### 银行到款（bank_payment）与研究生收入（graduate_income）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 金额字段 | Dart 侧是 `BigInt?`（`totalCents` / `deductionCents` / `actualCents` / `depositCents` / `cashCents` / `beforeTaxCents` / `afterTaxCents` / `taxCents`） | Rust 把两位小数字符串换算成精确整数分；`null` 表示**服务在那一列什么都没印**，渲染成空而不是 `0.00`。App 不得转成 `double` 再格式化 |
| 计数与总数 | `receiptCount` / `GraduateIncomePage.total` 是 `BigInt` | 经 `_platformInt64ToBigInt` 转换，不用可能丢精度的 `int` |
| 两个账本 | `BankLedger.main` 与 `BankLedger.foundation` 是**两条路径**，不是一次合并读取 | 切账本会重新 handoff；UI 需要分别请求并分别展示，不要把两次结果合并成一个总数 |
| 年份清单 | 服务的年份表单定义了这个账号有到款记录的年份 | 读取按该清单批量取，调用方不能凭空指定年份；空年份表单是**失败**而不是“无到款” |
| 收入日期区间 | 两个边界必须是八位 `YYYYMMDD` | 非法区间在**发请求之前**被拒（`invalid_input`），App 不要把这些文本拼进任何请求 |
| 空结果 | 只有响应确实带回格式良好的结构时才产生空结果 | 解析失败会抛 `TsinghuaKitException`；App 不能把异常渲染成“没有到款记录” |
| 主机名 | 两个主机名是从参考实现的主机表**推断**的 | 线上可用性未验证，需另行真实只读验收 |

### 发票（invoice）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 金额字段 | Dart 侧是 `BigInt`（`billAmountCents` / `invoiceAmountCents` / `taxAmountCents` / `Page.total`） | 服务给的是两位小数字符串，Rust 换算成精确整数分；App 不得转成 `double` 再格式化，否则报销金额会漂移 |
| 凭证引用 | `InvoiceRecord.referenceId` 是不透明句柄 | 它**不是**服务 URL 或记录标识，只对同一 Client 的**最近一次** `list` 结果有效；换页、刷新、会话失效后即作废，App 不得持久化或跨 Client 复用 |
| 空列表 | `total == 0` 且 `records` 为空是**有效答案** | 只有在响应带回格式良好的记录数组时才产生；解析失败会抛 `TsinghuaKitException`，App 不能把异常也渲染成“没有发票” |
| 凭证字节 | `InvoiceDocument.bytes` 只在响应**真的**是那份 PDF 时返回 | 200 但不是 PDF 的响应会失败；App 不得把任意字节当凭证保存或展示 |

### 教学评估（assessment）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| `diagnostic_code` → 稳定错误码 | Rust 侧已分类，App 只消费 `service`/`code` | `assessment_not_open` ⇒ `not_available`；`assessment_auth_required` ⇒ `session_expired`；`assessment_origin`/`assessment_path` ⇒ `redirect_refused`；其余保持 `invalid_response`/`service_unavailable` |
| `not_available` 文案 | `lib/data/tsinghua_kit_failure.dart` | 服务自己的“当前未开放”是一个**状态**，不是失败：`assessment` 域给“当前不是教学评估填写时间”，共享表给“该功能当前未开放”。两条文案都不含“重试”措辞，因为没有可重试的动作 |
| 行引用 | Dart 只拿到 `referenceId`（字符串句柄，不是服务路由，也不带行序号） | 它只对同一 Client 的**最近一次** `list` 结果有效，随 Rust 会话失效而失效；App 不得持久化或跨 Client 复用 |
| 表单读取（`form`） | Dart 侧的 `AssessmentForm` 是**显示副本** | 它带课程名、当前分数/评语、每位教师或助教的每题题干与当前答案、以及 `fieldCount`，但**不带**任何可提交回去的状态。把它回传不是提交；答案必须按 `referenceId` 送回 |
| 答案形状 | `AssessmentAnswers` 必须与服务渲染的表格**逐位置一致** | 人数或题数少送一律被拒（`invalid_input`），不会被当成“其余保持原值”——“我没提到的答案”和“我想保持原样的答案”不是同一个请求。`comment` 为 `null` 才是“保持服务当前值”，空串是“清空” |
| 提交是一次性写操作 | `submit({answers})` 只派发一次 | `outcome_unconfirmed` 表示“已发出但结果不明”：App **不得**自动重试，也不得在 UI 上渲染成成功；只有重新 `list()` 才能知道服务到底存了什么。同一行的第二次提交在会话内被拒，直到一次新的列表读取 |
| 两个错误码不能混用 | `invalid_input` vs `outcome_unconfirmed` | 前者是调用方送错值（越界分数、形状不符），改正后可在**同一张表单**上重送，不必重新读取；后者不能重送。把两者渲染成同一句文案会让“你填错了”和“我不知道发生了什么”对用户变成一件事 |

## 切换前必须完成

1. 登录页说明文案：“密码加密保存在 App 私有目录”改为普通 JSON 事实（可被同一系统用户读取；每次登录显式选择保存）。
2. 将 `lib/main.dart`、认证 provider 与生产路由切到唯一 `TsinghuaKitClient`，并删除 `FrbCampusRuntimeGateway`、`lib/src/rust`、旧 gateway DTO/验证器。
3. 静态门禁：`lib/` 拒绝 `package:shuimuli/src/rust` 生产导入；锁文件与插件解析到同一 SDK SHA。
4. Linux/Windows `generated_plugins.cmake` 的 jni FFI 项：已核对为 Flutter 工具依据依赖解析生成（`path_provider_android 2.3.1` → `jni`/`jni_flutter`），保留原样、不手工删改；这两个平台尚未实际构建，不得宣称已验证。
5. 新 App 同 Runtime 只读验收（脱敏 `backend-live-results.json`）；不得复用旧 `v0.1.1` 报告。

### 新闻写操作（news writes）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 写操作的入参 | 只接受本 Client 自己的读发出的引用：收藏要当前页的 `NewsArticleReference`，订阅删除要最近一次订阅读的 `NewsSubscriptionReference`，订阅新增要最近一次目录读的频道/来源引用 | 服务侧 id 由 Rust 保管；引用绑定账号、链接快照代数（收藏）或 300 秒窗口（订阅选择）。App 不得拼服务 id、不得持久化引用、不得跨 Client 复用；换了列表就要让用户重新选 |
| 结果未确认 | `outcome_unconfirmed` 是**已发出、结果不明**，不是失败 | 必须按「请勿重复提交」渲染并引导重新读列表；**不得自动重试**、不得当作成功、不得据此更新本地的收藏/订阅状态。对应的引用此时已被消费，同一个 Client 无法再发一次 |
| 重复的订阅条件 | 同一条件在一个会话内只发一次（服务会把重复条件存成两条规则） | 拒绝发生在 Rust 内、服务端看不到第二次；只有**一次新的订阅列表读**才让同一条件可以再次添加。App 不要为此自己维护去重表，也不要提示用户「再点一次试试」 |
| 收藏写后的列表 | 收藏写会改变列表/搜索缓存里的收藏标记，Rust 会把该账号写时刻之前的页面缓存作废 | App 不要自建列表缓存并据此显示收藏状态；重新读一次列表即可拿到服务自己的答案 |
| `invalid_input` | 订阅条件不合法（既没有频道也没有来源）在**发请求之前**被拒 | 与未确认是**两个不同**的错误码：前者可在同一界面上改正后重送，后者不能 |
| 令牌与文案 | 引用、`_csrf`、订阅规则 id 都留在 Rust 与桥接层 | 桥接 `Debug` 已脱敏；App 不得写进日志、不得当作用户可见文案；四条写路由的线上可用性未验证 |

### 图书馆座位预约与取消（library reservations）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 预约的入参 | 只接受本 Client 自己的读发出的引用：座位要当前 `seats()` 结果里的 `LibrarySeatReference`，开放时段要同一路读出的 `LibraryTimeWindowReference`，取消要最近一次 `reservations()` 的 `LibraryReservationReference` | 服务侧的座位 id、取消标识符与 `access_token` 都由 Rust 保管；App 不得拼 id、不得持久化引用、不得跨 Client 复用。换了楼层/日期/分区或换了预约记录，就要让用户重新选 |
| 座位类目 | `type`（服务侧 `area_type`）不是 App 的参数 | 它取自 Rust 刚读到的座位清单，并**按 (分区, 时段) 双键**保管，避免拿一个没读过的时段去预约。App 不要自己维护"哪个座位属于哪类"的表 |
| 结果未确认 | `outcome_unconfirmed` 是**已发出、结果不明**，不是失败 | 必须按「请勿重复提交，可刷新预约记录查看」渲染；**不得自动重试**、不得当作成功、不得据此把座位从本地列表里划掉。对应的引用此时已被消费，同一个 Client 无法再发一次 |
| 座位不可预约 | `not_available` 是服务或本地清单对该座位的表态 | 引导用户**重新读座位**再选，而不是重送同一请求 |
| 没有预约凭据 | `unsupported` 表示服务页面上没有可用的一次性令牌，因此**请求根本没有发出** | 不要提示「稍后重试即可成功」；按"服务未提供预约凭据、预约未发起"如实呈现，并让用户重开图书馆页面 |
| 会话过期与网络失败 | 复用共享文案表（`session_expired` / `network_unavailable`），不新增图书馆专用行 | 这两条在共享表里已经表述正确；加专用行只会把同一件事说成两套话 |
| 令牌与文案 | 引用、`access_token`、取消标识符都留在 Rust 与桥接层 | 桥接 `Debug` 已脱敏（预约行只留 `cancellable`）；App 不得写进日志、不得当作用户可见文案；三条路由的线上可用性未验证 |

### 图书馆插座开关（library socket switch）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 入参 | 与座位预约**完全相同**的两个引用：分区来自当前 `seats()` 结果的 `LibraryAvailabilityReference`，座位来自同一路结果的 `LibrarySeatReference` | 这条写不引入任何新引用类型，也没有新的"插座句柄"。服务侧的座位 id 由 Rust 保管，App 不得拼 id、不得持久化引用 |
| 与预约的区别 | 插座开关**不消费**座位引用 | `sockets()` 正是以该座位引用为键的，删掉它会让「结果未确认后重读插座状态」变得不可达。App 不得因为写完就丢弃座位引用 |
| 结果未确认 | 同样是 `outcome_unconfirmed`：**已发出、结果不明**，不是失败 | 按共享的图书馆文案渲染（「请勿重复提交，可刷新预约记录或插座状态查看」）；**不得自动重试**、不得当作成功、也不得据此反转本地显示的插座状态 |
| 座位引用失效 | `context_mismatch` / `not_available` 与预约同义：该座位不在本 Runtime 最近读到的清单里 | 引导用户重新读座位后再操作，而不是重送同一请求 |
| 会话过期 | 这条写**不需要**预约令牌，因此不会出现预约的 `unsupported` | 若服务侧会话过期，仍走共享的 `session_expired` |
| 令牌与文案 | 请求体只含 `seatId` 与 `isavailable`，不含 `access_token`、不含账号 id | 桥接 `Debug` 只打印这两个字段名与布尔方向，不打印座位号；App 不得把座位号写进日志或用户可见文案；这条路由的线上可用性未验证 |

### 馆藏教参（reserves）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 书目句柄 | 每行只有一个 `ReservesBook.referenceId` | 只对产生它的**那一次检索**有效；换一次检索、换一个 Client 或会话失效后都解析不了。App 不得持久化、不得跨 Client 复用、不得试图拼服务端 `bookId`（那个 id 只留在 Rust 与适配器内） |
| 检索书名 | 传**原文**即可 | Rust 用服务自己的 `%uXXXX` 私有转义编码（UTF-16 码元，非 BMP 字符变成两个代理转义）。App **不要**自己预先编码，也不要把编码后的串展示给用户 |
| 空目录与坏页面 | 总数为 0 的空结果是**服务自己说的**（页面印了 `共 0 条结果,0 页`） | 缺计数器、缺字段、缺书名或缺标识一律是**读取失败**；App 不得把失败渲染成「没有这本书」 |
| 登录失效 | `请您登录个人INFO账户查看教参全文` ⇒ `session_expired` | 这是 INFO/WebVPN 会话失效，**不是**空目录，也不是教参平台自己的账号；走既有的登录引导，不要提示用户去登录教参平台 |
| 数字字段 | `total` / `pageCount` 是 `u64` → Dart `BigInt` | 不得经 `double`；`page` 是 `int`（服务接受的有界页码），上限 `ReservesClient.maxPage == 1000` |
| 图片与章节链接 | 已被 Rust 改写回本模块自己的映射源 | App 可以直接把 `imageUrl` / 章节 `url` 交给图片或外链组件，但**不要**自己去抓取：全文阅读需要一次本引擎刻意不实现的校园身份登录，SDK 里因此没有该入口 |
| 详情失败不重试 | 会话过期时详情读**直接失败**，提示重新检索 | 重建适配器会丢掉书目标识，所以透明重试会读到另一本书；App 必须按提示让用户重新检索，而不要自动重放同一个句柄 |
| 线上状态 | 馆藏教参域的**线上可用性未验证** | 需要另行真实只读验收；在此之前不得把 fixture 或空结果当成线上证据，也不得声称全文可读 |
| 错误文案 | `reserves` 服务回退**尚未添加** | 接入时按 `session_required` / `session_expired` / `invalid_input` / `network_unavailable` / `service_unavailable` / `redirect_refused` / `invalid_response` / `not_available` 映射到共享码，不要为它新造一套 |

### 研读间（library_room）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 没有第二套登录 | 会话过期就是 INFO/WebVPN 会话过期（`session_expired`） | 参考实现的 `cab` 策略是一次校园身份登录，且**登录应用 id 由响应决定**（从 `/ic-web/auth/address` 的正则里取出），本引擎刻意不实现；参考的 `userInfo` 探针存在的唯一目的就是判断要不要跑那次登录，因此也**从未被请求**。App 走既有登录引导，**不要**提示“登录研读间账号”，也不要提示“重新登录即可恢复”——那条路径在 SDK 里不存在 |
| 无缓存、每次实时读 | 目录与本人预约都不缓存 | 房间可能被撤下或重新开放，留存目录会把不可预约的房间显示成可预约；App 不要自建缓存，也不要跨页面复用一次目录的展示结论 |
| 空目录与坏页面 | 空房间列表只能来自服务自己带的空数组（信封 `{"code": 0, "data": …}`） | `code` 非 0、缺 `data`、缺字段、缺名字一律是**读取失败**；App 不得把失败渲染成“当前没有可预约房间” |
| 非登录页的 HTML | 只有共享分类器认出的 WebVPN 门户页/超时页才是 `session_expired` | 其余 HTML 是 `invalid_response`（本模块的 `library_room_envelope`）。App **不要**把任何解析失败都引到登录引导上，否则会把一次部署变化说成“你掉线了” |
| 日期窗口 | `begin` / `end` 是 `YYYY-MM-DD`，都在**发请求之前**由 Rust 校验 | 反向窗口、非法日期（如 `2026-02-30`）、超过 `LibraryRoomClient.maxWindowDays == 31` 天的窗口一律 `invalid_input` 且**零请求**；App 不要自己拼区间、不要靠重试试探上界，也不要把未补零的日期当成服务需要的格式 |
| 成员与句柄 | `LibraryRoomMember` 只有**打印姓名**；预约行**没有取消句柄** | 服务同时发的**校园账号名刻意没有投影**，取消句柄也刻意没有投影；这个 Client 里**根本没有**预约、取消、改联系方式的方法、常量或类型——不可达比被守卫更强，App 不要试图拼端点 |
| 数字类型 | `deviceId` / `minReserveMinutes` / `kindId` 是 `u64` → Dart `BigInt`；`roomCount` 是 `u32` → 普通 `int` | 两者在 Dart 侧类型**不同**，不要统一成一种；设备号是服务自己印在房间页上的标识，不是秘密，但也不得当成可拼进 URL 的路由 |
| 线上状态 | 研读间域的**线上可用性未验证** | 需要另行真实只读验收；在此之前不得把 fixture 或空结果当成线上证据，也不得声称预约可用 |
| 错误文案 | `library_room` 服务回退**尚未添加** | 接入时按 `session_required` / `session_expired` / `invalid_input` / `network_unavailable` / `service_unavailable` / `redirect_refused` / `invalid_response` / `not_available` 映射到共享码，不要为它新造一套；`not_available` 在这里表示服务自己用非零 `code` 关掉了这个能力，不是失败 |

### 宿舍电费密码重置（dorm password reset）的 App 侧投影

| 事项 | 处理 | 说明 |
| --- | --- | --- |
| 一次结果的两类含义 | `outcome_unconfirmed` = **已经发出去了，效果未知**；**没有**"被拒绝"这个结果 | 这条路由的响应从未被任何客户端观测过（参考实现丢弃返回值），因此不存在可识别的拒绝文案。App **不得**把 `outcome_unconfirmed` 渲染成失败、不得提示"输入有误"、也不得让用户重试——只能提示"请勿重复提交"，让用户自己去用电页面确认新口令是否已生效 |
| 绝不自动重试 | 结果未确认时**不许**重试、不许自动重登后重发 | 一次可能已经生效的改密再发一次就是**重放**；这也意味着 App 不要做"失败后自动再点一次"的任何逻辑，不要加"重试"按钮指向同一次改密 |
| 会话未建立 | **在发请求之前**就报 `session_required`（`dorm` 服务），**不是** `outcome_unconfirmed` | 提示语必须是"请先打开宿舍电费页面"（那一次读取会建立并证明这条会话），不要写成"请重试"——一个根本没发出去的请求与一个效果未知的请求不能是同一句话 |
| 口令的进出 | 方法只有**一个入参**（新口令）；旧口令**不接受**、新口令**不返回**、不进任何 DTO、日志或错误 | Rust 侧 `DormPassword` 用零化包装、`Debug` 只打印字符数、用后 `zeroize`；服务自己的客户端送的是**空旧口令**，这是服务客户端的既定行为，App 不要试图补一个旧口令进去 |
| 本地边界 | `ElectricityClient.maxHomePasswordChars == 64` 是 **SDK 自己的**本地上界（服务端规则未被观测） | 空串、纯空白、含控制字符、超长一律在**任何请求存在之前**判 `invalid_input` 且**零请求**；App 只需做长度与"两次输入一致"的表层校验，**不要**先行 `trim`（trim 会把一个不同的口令悄悄变成一个正确的口令） |
| 请求体 | 提交体是这一会话真正取回的那张页面的隐藏字段**原样回显**加上 SDK 自己设置的四个字段 | 表单状态属于服务，App 不需要、也**不能**自己构造请求体；适配器不暴露表单给调用方 |
| 映射与登录 | 复用**读半已经证明过的那条电费会话**，不新建 Cookie jar | 该路由与电费页是同一张映射根（参考库这两条 URL 的前缀映射 token 完全相同）。参考实现给这条路由登记的 `"id"` 恢复策略是一次**校园身份登录**（会把账号口令 POST 到 `id.tsinghua.edu.cn`），本引擎刻意不实现，那个应用 id 只作文档常量、**没有**登记为漫游 selector；因此这个域**没有**"另开一次登录就能恢复"的路径，会话过期走既有的电费/INFO 引导 |
| 线上状态 | 该路由的**线上可用性未验证** | 按本仓库约定，密码重置**一律不进入只读验收**，也未对任何真实账号发起；在此之前不得用 fixture 或空结果冒充线上证据，也不得声称改密可用 |
| 错误文案 | `dorm` 服务回退**本批未添加** | 接入时按 `session_required` / `session_expired` / `invalid_input` / `outcome_unconfirmed` / `network_unavailable` / `service_unavailable` / `invalid_response` 映射到共享码，不要为它新造一套；`outcome_unconfirmed` 必须有专有文案（"请勿重复提交，可打开宿舍电费页面确认"） |

## 已发现并处理的 SDK 缺口

- `ServiceHallDirectory` 未被公共入口 `package:tsinghua_kit/service_hall.dart` 导出（消费者无法拼写该类型）。**已修复并发布**：public commit `7d28a58` 在 `lib/service_hall.dart` 导出该类型并补了公共入口测试；App 的 `pubspec.yaml` 已把 pin 从 `3eb896c` 提升到 `7d28a58`，`lib/data/tsinghua_kit_service_hall_read.dart` 与 `lib/state/tsinghua_kit_thos_controller.dart` 中两处 `package:tsinghua_kit/tsinghua_kit.dart` 的临时导入工作区已删除，恢复为经 `service_hall.dart` 别名的 `provenance.ReadResult<sdk.ServiceHallDirectory>`。

## 证据

- SDK：`dart analyze lib/service_hall.dart test/public_entrypoints_test.dart`（无问题）；`flutter test test/public_entrypoints_test.dart`（通过）。
- App 第 1 批（错误映射 / 双域认证 / THOS）：8 个文件 `dart analyze` 无问题；`flutter test test/tsinghua_kit_failure_test.dart test/tsinghua_kit_auth_controller_test.dart test/tsinghua_kit_thos_controller_test.dart` 20 个用例全部通过。
- App 第 2 批（Registrar/Calendar）：`flutter test test/tsinghua_kit_failure_test.dart test/tsinghua_kit_registrar_controller_test.dart` 11 个用例全部通过。
- App 第 3 批（News）：`flutter test test/tsinghua_kit_news_controller_test.dart` 4 个用例全部通过。
- App 第 4 批（Learn）：3 个用例全部通过（`dart analyze` 无问题）。
- App 第 5 批（Campus Card / Electricity）：7 个用例全部通过（Campus Card 4 + Electricity 3；`dart analyze` 无问题）。
- App 第 6 批（Library / Classrooms / Network）：7 个用例全部通过（Library 2 + Classrooms 2 + Network 3；`dart analyze` 无问题）。
- App 本轮 pin 提升后：`flutter analyze lib test` 无问题；`flutter test test/tsinghua_kit_failure_test.dart` 7 个用例全部通过（含新增的 `redirect_refused` 文案用例）；涉及 Service Hall / THOS 的定向用例通过。
- macOS debug 构建：`flutter build macos --debug --no-pub` 在本机 exit 0，产物 `build/macos/Build/Products/Debug/shuimuli.app`；仅剩 Flutter 关于 `tsinghua_kit` 插件尚未支持 Swift Package Manager 的提示（工具级警告，非构建失败）。
- 本轮 App 定向测试合计 52 个用例全部通过（第 1-6 批）；均为离线 fake，不产生真实账号请求。
- 第 7 批（2026-09-29，错误文案）：`flutter test test/tsinghua_kit_failure_test.dart` 8 个用例全部通过，新增“关闭的评估窗口是状态而非失败”（`assessment:not_available` 与共享 `not_available`）以及 `program` / `physical_exam` / `assessment` 三个服务回退用例；`flutter analyze lib test` 无问题。本轮仍为离线映射，不产生真实账号请求。
- 测试边界：SDK 的短期引用（News 文章/Service Hall 阶段/Learn 课程、作业、文件）是不可伪造类型，离线 fixture 只能覆盖可构造的路径；引用传输由 SDK 侧测试与后续同 Runtime 只读验收覆盖。
- 第 8 批（2026-09-29，pin 提升到教学评估提交域）：`flutter pub get` 将 `pubspec.yaml` 与锁文件一并解析到 `14f430af5376e02716eb4c36ce1c43531fd88cfa`（版本仍为 `0.2.0-alpha.1`）；`flutter analyze lib test` 无问题。本批**只提升 pin 并更新文档**，没有新增 App 代码：评估提交尚无 seam、页面或文案行，App 不得因为 SDK 已具备该能力就先在 UI 上暴露一个半成品入口。本轮未执行真实账号登录或学校服务请求。
- 第 9 批（2026-09-29，文档记录洗衣与订水两个新 SDK 域）：SDK 侧新增宿舍洗衣机与清紫源泉订水两个**无校园账号绑定的第三方只读域**（已在 `main` 上发布为 `37d4182`，本仓库的 pin 已在第 10 批一并提升）。本批**只更新文档**（本清单的域行与投影规则、迁移规划的一条记录），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行：这两个域的登录门禁结论（不加）与「不得与账号数据混排」需要先由产品侧确认，App 不得先暴露半成品入口。本轮未执行真实账号登录或第三方服务请求；两个域的线上可用性仍未验证。
- 第 10 批（2026-09-29，pin 提升到洗衣与订水域）：`flutter pub get` 将 `pubspec.yaml` 与锁文件一并解析到 `37d4182773c5eaf862e3d40a90cf0c9c7689b831`（版本仍为 `0.2.0-alpha.1`）；`flutter analyze lib test` 无问题。本批**只提升 pin 并更新文档**，没有新增 App 代码：洗衣与订水两个域尚无 seam、页面或 `laundry` / `water` 文案行，App 不得因为 SDK 已具备该能力就先在 UI 上暴露一个半成品入口——尤其是这两个域**不需要登录**，先做入口就是在造一个不存在的门禁。本轮未执行真实账号登录或第三方服务请求；三家洗衣厂商与订水厂商的线上可用性仍未验证。
- 第 11 批（2026-09-29，文档记录体育场馆这个新 SDK 域）：SDK 侧新增**只读**的体育场馆资源与预约记录域（复用既有 INFO/WebVPN 漫游握手，未新增登录方式）。本批**只更新文档**（本清单的域行与投影规则、迁移规划的一条记录），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行：该域的时段令牌、手机号与「无写操作」三条结论需要先由产品侧确认展示方式，App 不得先暴露半成品入口。本轮未执行真实账号登录或场馆服务请求，也未发起下单、支付、退订或手机号更新（当时的 SDK 尚无写半）；该域的线上可用性仍未验证。（**后续更正**：SDK 已于 2026-09-30 补上下单、退订与验证码读，见下方第 21 批与投影表；支付仍不可达，改手机号在引擎模块内实现但**没有**跨过桥。）
- 第 12 批（2026-09-29，pin 提升到体育场馆域）：`flutter pub get` 将 `pubspec.yaml` 与锁文件一并解析到 `7e8e1eac8a3e305f1114730a1746ba0813ec0e47`（版本仍为 `0.2.0-alpha.1`）；`flutter analyze lib test` 无问题。本批**只提升 pin 并更新文档**，没有新增 App 代码：体育场馆域尚无 seam、页面或 `sports` 文案行，App 不得因为 SDK 已具备该能力就先在 UI 上暴露一个半成品入口。本轮未执行真实账号登录或场馆服务请求，也未发起下单、支付、退订或手机号更新；该域的线上可用性仍未验证。
- 第 13 批（2026-09-29，pin 提升到成绩旧绩点口径）：`flutter pub get` 将 `pubspec.yaml` 与锁文件一并解析到 `3e46c380948e8ee0817eaa80135d24601da7ee1b`（版本仍为 `0.2.0-alpha.1`）。本批**只提升 pin、修正一处测试构造并更新文档**：SDK 在既有成绩域的 `CourseGrade` 上新增了必填的 `oldGradePoint`，因此 `test/tsinghua_kit_registrar_controller_test.dart` 的 fake 构造必须一并补上该字段（`flutter analyze lib test` 无问题；`flutter test test/tsinghua_kit_registrar_controller_test.dart` 5 个用例全部通过），此外**没有**新增 seam、页面或文案行。成绩页（`lib/features/registrar/registrar_read_pages.dart`、`lib/features/services/service_workspace_content.dart`）目前只显示服务自己的 `gradePoint` 并据此求平均；新字段是**本地派生口径**而非第二个服务值，在页面显式标注「哪套口径」之前**不得**把它加进任何平均、加总或排序，也不要把它渲染成一个没有标签的数字。
- 第 14 批（2026-09-29，pin 提升到新闻写操作域）：`flutter pub get` 将 `pubspec.yaml` 与锁文件一并解析到 `711e15e110ce77a032bedf9287397c8519069a6b`（版本仍为 `0.2.0-alpha.1`）；`flutter analyze lib test` 无问题；`flutter test test/tsinghua_kit_failure_test.dart` 9 个用例全部通过（新增「未确认的写操作不得读成可重试失败」一条）、`flutter test test/tsinghua_kit_news_controller_test.dart` 4 个用例全部通过。本批**提升 pin、补三条错误文案并更新文档**，没有新增 seam、页面或调用点：`lib/data/tsinghua_kit_news_read.dart` 仍只有读，App 不得因为 SDK 已有写能力就在 UI 上先暴露一个半成品入口——写入参只接受 Rust 发出的引用，未确认的结果必须按「请勿重复提交」渲染。本轮未执行真实账号登录或学校服务请求，**也未对任何真实账号发起写操作**；四条新闻写路由的线上可用性仍未验证。
- 第 15 批（2026-09-29，pin 提升到图书馆座位预约写操作域）：`flutter pub get` 将 `pubspec.yaml` 与锁文件一并解析到 `473a8fed7ef1227d538512f59c66bcb870126e53`（版本仍为 `0.2.0-alpha.1`）；`flutter analyze lib test` 无问题；`flutter test test/tsinghua_kit_failure_test.dart test/tsinghua_kit_library_controller_test.dart` 12 个用例全部通过（新增「未确认的图书馆预约不得读成可重试失败」一条，覆盖 `outcome_unconfirmed` / `not_available` / `unsupported` 三条码）。本批**提升 pin、补五条错误文案并更新文档**，没有新增 seam、页面或调用点：`lib/data/tsinghua_kit_library_read.dart` 仍只有读，App 不得因为 SDK 已有写能力就在 UI 上先暴露一个半成品入口——预约与取消的入参只接受 Rust 发出的引用，未确认的结果必须按「请勿重复提交」渲染。本轮未执行真实账号登录或学校服务请求，**也未对任何真实账号发起预约或取消**；三条路由的线上可用性仍未验证。
- 第 16 批（2026-09-30，pin 提升到图书馆插座开关域）：`flutter pub get` 将 `pubspec.yaml` 与锁文件一并解析到 `1748bad98f122a348a8e55b90e8d0bb8484692b4`（版本仍为 `0.2.0-alpha.1`）；`flutter analyze lib/data/tsinghua_kit_failure.dart test/tsinghua_kit_failure_test.dart` 无问题；`flutter test test/tsinghua_kit_failure_test.dart` 10 个用例全部通过。本批**提升 pin、调整两条既有图书馆文案并更新文档**，没有新增 seam、页面或调用点：`outcome_unconfirmed` 的措辞从「可刷新预约记录查看」改为「可刷新预约记录或插座状态查看」（插座开关刻意不消费座位引用，所以插座读在写之后仍然可用，这也是那条恢复路径），`invalid_input` 从「图书馆预约请求无效」改为「图书馆请求无效」（插座开关也走这条码），`unsupported` 的措辞保持不变并补注它**只**适用于预约——插座开关不带预约令牌，因此不会出现这条码。App 侧仍未接入任何图书馆写：调用点只接受 Rust 发出的引用，未确认的结果必须按「请勿重复提交」渲染。本轮未执行真实账号登录或学校服务请求，**也未对任何真实账号发起插座开关**；这条路由的线上可用性仍未验证。
- 第 17 批（2026-09-30，文档记录馆藏教参这个新 SDK 域）：SDK 侧新增**只读**的馆藏教参检索与书目详情域（新的固定 WebVPN 映射 `e2f25299…`，主机 `reserves.lib.tsinghua.edu.cn`，仍在既有 INFO/WebVPN 会话内，未新增登录方式；参考实现给这个应用登记的 `"id"` 恢复策略是一次校园身份登录，本引擎刻意不实现，会话过期统一报 `session_expired`）。本批**只更新文档**（本清单的域行与投影规则、迁移规划的一条记录），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行：该域的书目句柄、空目录与读取失败的区分、以及「全文阅读在 SDK 里不存在」三条结论需要先由产品侧确认展示方式，App 不得先暴露半成品入口。本轮未执行真实账号登录或学校服务请求，也未尝试教参全文阅读；该域的线上可用性仍未验证。
- 第 18 批（2026-09-30，文档记录研读间这个新 SDK 域）：SDK 侧新增**只读**的研读间房间目录与本人预约域（新的固定 WebVPN 映射 `f3f643d2…`，主机 `cab.lib.tsinghua.edu.cn`，仍在既有 INFO/WebVPN 会话内，未新增登录方式；`Service::LibraryRoom` 早已存在）。它与馆藏教参的差别是**参考的 `cab` 恢复策略是一次校园身份登录、且登录应用 id 由响应决定**，本引擎刻意不实现，策略名只作文档常量、参考的 `userInfo` 探针也从未被请求，因此这个域**没有那种“再登录一次就该恢复”的路径**。本批**只更新文档**（本清单的域行与投影规则、迁移规划的一条记录），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行：该域“没有第二套登录”这条结论需要先由产品侧确认文案口径，App 不得先暴露一个会引导用户去登录研读间应用的半成品入口。本轮未执行真实账号登录或学校服务请求，**也未试图预约、取消或修改联系方式**（这些路由在 SDK 里根本不存在）；该域的线上可用性仍未验证。
- 第 20 批（2026-09-30，文档记录宿舍电费密码重置这个新 SDK 写操作）：SDK 在**既有**宿舍电费域上补了一个**一次性写**（`client.electricity().resetHomePassword(newPassword:)`），落在既有 `Service::Dorm` 与既有电费映射根上，**没有**新增 selector、映射、主机、服务或认证方式：该路由与电费读取页是同一个遗留应用的同一张映射根（参考库两条 URL 的前缀映射 token 完全相同），因此复用读半已经证明过的那条电费会话，不新建 Cookie jar、不新建 Runtime。参考实现给这条路由登记的 `"id"` 恢复策略是一次**校园身份登录**（会把账号口令 POST 到 `id.tsinghua.edu.cn`），本引擎刻意不实现，那个应用 id 只作文档常量、**没有**登记为漫游 selector。这条路由的响应**从未被任何客户端观测过**（参考实现 `await uFetch(...)` 后丢弃返回值），因此 SDK 里**没有**“被拒绝”这个结果：一个带失败标记的回答也只能是 `outcome_unconfirmed` 而不是“没改成”。本批**只更新文档**（本清单的域行与投影规则、迁移规划的一条记录），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行：该域的“没有拒绝态”“未确认绝不重发”“先开电费页建立会话”三条结论需要先由产品侧确认文案口径，App 不得先暴露一个会提示“重试”或“输入有误”的半成品入口。本轮未执行真实账号登录或学校服务请求，**也未修改任何账号的口令**；该路由的线上可用性仍未验证，且按仓库约定密码重置一律不进入只读验收。

- 生产 App 未切换，真实账号请求未在本轮新增路径上执行。

- 第 19 批（2026-09-30，文档记录校园卡自身的写操作）：SDK 在**既有**校园卡域上新增五个**一次性写**（挂失/解挂/交易密码修改/限额修改/圈存充值），全部落在既有 `card.tsinghua.edu.cn` 与既有 `Service::CampusCard` 上，全部 `POST` + JSON 且无 CSRF，因此没有新增 selector、映射、主机、服务或认证方式。写半与只读半共用同一份 card SSO 会话，卡号由 Rust 重读账户取得并再次按会话账号校验，交易密码用零化包装且不进任何 DTO/日志，**结果未确认绝不重发**（重发就是重放）；服务自己的拒绝（`authentication_rejected`）与结果未知（`outcome_unconfirmed`）是两个不同的码。支付码在本层**不存在**：卡的另一充值入口返回一次性支付链接、且被一个属于 App 专属后端（本仓库刻意不实现）的版本探针挡着，因此只作文档常量记录。本批**只更新文档**（本清单的域行与投影规则、迁移规划的一条记录），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行。本轮未执行真实账号登录或学校服务请求，**未挂失、未解挂、未改密、未改限额、未转账**；五条路由的线上可用性仍未验证，且按仓库约定这些写操作一律不进入只读验收。
- 第 21 批（2026-09-30，文档记录体育场馆的写入半）：SDK 在**既有**体育场馆域上补了三个**一次性写/读**——订单表单自己的图片验证码（`client.sports().captcha()`）、下单（`client.sports().makeOrder(slot:captcha:)`）与退订（`client.sports().cancelReservation(reservation:)`）。三条路由全部落在既有 `50.tsinghua.edu.cn`、既有映射 `a5a70f88…` 与既有 `Service::Info` 上，写半与只读半共用同一份 INFO/WebVPN 会话，**没有**新增 selector、映射、主机、服务或认证方式。本批**只更新文档**（本清单的域行与投影规则、迁移规划的一条记录），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行：该域的“未确认绝不重发”“拒绝与未知是两个码”“退订没有拒绝态”“支付在本层不可达”四条结论需要先由产品侧确认文案口径，App 不得先暴露一个会提示“重试”、会把未确认渲染成失败、或会暗示“已支付”的半成品入口。**资金结算刻意不可达**：`zjjsfw` 映射 `f6f60c93…`、主机 `fa-online.tsinghua.edu.cn` 与三条支付路径只作**文档常量**记录，**没有**登记为漫游 selector（多登记一条映射的唯一用途就是携带支付凭据），SDK 里也不存在任何支付方法或类型，因此下单**不等于**付款。本轮未执行真实账号登录或学校服务请求，**也未对任何真实账号发起下单或退订**；两条写路由的线上可用性仍未验证，且按仓库约定预约下单与退订一律不进入只读验收。


- 第 22 批（2026-09-30，文档记录 SDK 只读验收脚本补齐全部可读域）：SDK 侧把终端只读验收脚本（`tsinghua_kit_check`，`terminal-check` feature）从 12 个服务键扩到 24 个，新增 **20 个只读检查项**，覆盖本轮之前**没有任何检查项**的一整片域：培养方案完成情况、体测成绩报告、教学评估问卷列表与首份真实问卷字段形状、电子发票列表与首张发票 PDF 字节、银行代发到款台账（主 / 基金会两张表）、研究生收入最近一年对账单、按课程号的课程成绩、体育场馆场地资源与本人预约记录、馆藏教参检索与书目详情、研读间房间目录与本人预约记录、本人图书馆座位预约记录、洗衣楼栋目录与房间读、订水账户查询。全部是**读**，没有一项写。检查项一律经由 runtime 自己的域读取方法，并拒绝任何非 live 结果，因此**空响应不会被当成通过**；样本来源都写成固定的、可复核的推导：课程号取自本轮 `learn_courses` 已读到的课程号字段（学号仍由 Rust 内部派生，脚本没有任何新交互提示），日期窗口是相对今天的固定偏移，体育场馆的场地表是文档常量（该服务没有任何“列出场馆”的读），馆藏检索用固定 ASCII 关键词，订水因为要一个只有本人知道的送水编号、而终端可接受的提示标签是封闭集合，**显式记为未验证**而不是猜一个编号。SDK 侧同时把脚本能报出的**每一个跳过原因**登记进固定词表，并加了一条扫源码的测试：以后再加跳过分支而忘记登记会当场失败。本批**只更新 Shuimuli 文档**（该清单的这一条），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行。SDK 本轮新增的 8 个文件全部是验收脚本、它的测试与文档（`cli_validation.rs` 的用例表与 `Evidence` 字段、`cli_read_only_acceptance_tests.rs`、`live_validation.rs` 的 App 侧台账选择器白名单、`telemetry_labels.rs` 的原因码词表），**没有**新增 selector、映射、主机、服务或认证方式，`runtime.rs` 一行未动，公开 surface 一行未变，因此 App 侧不需要为新入口或新文案做任何事。本轮未执行真实账号登录或学校服务请求；**每个新检查项的线上可用性仍未验证**，需另行真实只读验收，不得用参考库的 mock 或宽松空结果充当证据；按仓库约定，支付、充值、挂失/解挂、退订、宿舍密码重置、预约下单一律不进入只读验收，因此本节只补读半。

- 第 23 批（2026-09-30，文档记录洗衣域的一处进程级中止及其修复）：第 22 批脚本首次真实运行时，用户在交互终端看到 `identity` 失败、其余各项 `dependency_not_passed`，随后洗衣楼栋目录卡在 `in_progress` 并打印 `[ERROR][validation] verifier_panicked`，进程以 101 退出、后面每一项都变成 `interrupted`。SDK 侧定位到根因是**洗衣模块自己的名字排序函数不是全序**（数字出现在名字中途时，比较结果出现 `"1" < "A" < "A0" < "1"` 的环），标准库检测到违反即主动中止进程；修复是把排序改成真正的自然序（逐段比较，数字段按数值、且一律排在任何非数字段之前），并补了三条回归测试（603 个名字的穷举全序性质、旧环必须被该性质拒绝、以及"给人看的顺序"钉子）。这类缺陷**只在真实厂商数据上才触发**，离线 fixture 与 mock 都测不出来：它说明第 22 批把洗衣选进只读验收是对的——不真跑一次就永远发现不了。本批**只更新 Shuimuli 文档**（该清单的这一条），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行，也没有新增 selector、映射、主机、服务或认证方式，公开 surface 一行未变。同日已在 Flutter 已登录的同一台机器上、用 `--case` 定向只读跑通 `laundry_buildings` 与 `laundry_rooms` 两项（不导入 App 会话、不重登、单进程、共享一个 runtime），因此**这两项的线上可用性自此已验证**；同一天其余域仍是未验证。本轮未对任何真实账号发起写操作。

- 第 24 批（2026-09-30，文档记录统一身份认证的一处引导失败及其修复）：第 23 批修好洗衣之后重跑只读验收，用户在交互终端仍然看到 `[失败][identity] 统一身份认证 — other`，3 次 HTTP，74 项里除身份、洗衣、TUNET、订水共 6 项外全部 `dependency_not_passed`。SDK 侧定位到根因是**登录页解析器对孤立引号的近似假设**：9 月 30 日的线上登录页在信任浏览器提示里带了一个多余的引号（`style="color:#8b0000;""`，页面从 16572 字节涨到 18690 字节），HTML5 把那个引号当作**下一个属性名的开始**并照常渲染登录框，而开关式的标签扫描器把它当成“值的开始”、去找配对引号，一路吞到下一个引号为止——中间正好是登录表单本身，于是解析器对一个正常的登录页报“找不到登录表单”，最后被词表兜底成 `other`。修复只改**标签结束位置的判定**（引号只有在紧跟 `=` 时才开启属性值），没有放宽任何白名单、没有新增认证路径、没有第二套 Cookie jar、没有重登、没有自动重试、也没有动传输层：失败发生在**提交凭证之前**，属于同一份 transport 之后的 HTML 解析，按仓库分工留在 Rust 后端。同一个扫描函数在 SDK 里有 7 份拷贝（各域各一份，`campus_html` 供多个域共用），本轮**全部**打上同一条件并各自补测试——只修触发的那一份等于把缺陷留给另外六个域。同时把 `WebVpnIdentityError` 的 17 个变体从“一律归成 `other`”改成闭码（`identity_bootstrap_config/_network/_http/_route/_page/_login_form/_app_id/_form`，图形验证码沿用既有码），8 个新码登记进原因码词表与失败分类；面向用户的话术明确写成「统一认证引导未通过，请稍后重试（…）」——引导在提交凭证之前，**不能让人以为密码错了**。新增 7 条回归测试（两条真实形状 fixture、两条“真值不能被截断”、一条 runtime 端到端断言失败码/分类/无密码证据/每 origin 一次 GET 无 POST），并做**反向验证**：临时去掉该条件时 3 条新测试当场失败、加回即通过，而“真值不能被截断”那 2 条两种状态都通过，因此修复不会退化成“干脆不认引号”。本批**只更新 Shuimuli 文档**（该清单的这一条），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行，也没有新增 selector、映射、主机、服务或认证方式，公开 surface 一行未变。**线上可用性仍待验证**：本轮的证据是线上页面字节、匿名只读探针（修复前报“找不到登录表单”，修复后读到提交路径与表单字段）与反向验证过的 fixture，但 `identity_session` 尚未在真实账号下重跑通过，必须由用户在自己的交互终端重跑第 22 批的脚本才能把身份域及其下游标成已验证；在重跑之前不得用探针结果冒充线上验证结论。本轮未执行真实账号登录，也未对任何真实账号发起写操作。

- 第 25 批（2026-10-01，文档记录统一身份认证的第二处失败及其修复）：第 24 批之后重跑只读验收（构建指纹 `8e1750875bac`），身份项仍然失败，但形状不同：**5 次 HTTP**、失败在提交之后，日志显示提交返回 200 且 `login_form_present=true`、分类器却判成 `redirect_callback`，会话层照做去取那个"回调"，回来后既无表单也无票据，报 `MissingAnchorTicket`——它的公开话术不含"登录/会话/响应"任何关键词，被词表兜底成 `other`。SDK 侧定位到根因是**线上登录模板把「忘记密码」链接（`/f/recovery/password/reset`）放在登录表单内部**：引擎在没有票据时按文档顺序取第一个通过白名单的公开锚点，于是任何一张未登录/被拒绝的页面都恰好带着一个 `/f/` 前缀同源锚点，满足跳板判定后把纯登录页升格成 `RedirectCallback`——既掩盖真实的登录失败，又白花一个请求去读自助改密页。修复是给"无票据锚点升格"加一个前提：响应不含登录表单，或锚点是跨源白名单跳板 / 身份回调路径 / profile 自己的续接路由；同源 `/f/…`、`/b/…` 不再单独构成证据。两份线上抓取（18690 与 18292 字节，`has_login_form=true`）在旧判定下是 `RedirectCallback(/f/recovery/password/reset)`，新判定下是 `LoginPage`，于是同一条链在分类器处结束（`LoginPageReturned` → 公开话术含"登录" → `session`），不再发第 5 个请求；跨源的白名单续接行为不变（既有 OAuth/WebVPN 续接测试仍通过）。顺带修正两条陈旧断言：`navigation_query_allowed` 对 `/thu-oauth/` 的单个 `ticket=` 有明确放行分支，所以"broker 票据既不可导航也不可读"的旧说法与实现不符（这两条在修改前的 HEAD 上同样失败，不是本轮引入），现改为断言实现真正保证的性质——**broker 自己的票据是可导航的 Cookie 续接，但永远不会被当成服务票据**。本批**只更新 Shuimuli 文档**（该清单的这一条），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行，也没有新增 selector、映射、主机、服务或认证方式；改动全在同一个 Rust 引擎模块内，`docs/api-surface-baseline.json` 的公开条目不变。**线上可用性仍待验证**：`identity_session` 尚未在真实账号下重跑通过，必须由用户在自己的交互终端重跑第 22 批的脚本才能把身份域及其下游标成已验证；探针与抓取只能证明分类器，不能冒充线上验证结论。本轮未执行真实账号登录，也未对任何真实账号发起写操作。
- 第 26 批（2026-10-01，文档记录教参与研读间两处“恢复策略被当成常规漫游”的修复）：`run-20261001T035220Z-4b109a187c3c4b8781509f5d967645aa` 里馆藏教参检索、研读间房间目录、本人研读间预约记录三项全部 `info_handoff_result_with_object` 失败，两次握手的响应体都只有 **43 字节**（而真正的 INFO 漫游握手是 1197 字节，`yyfwid` 本身就要 32 字符）。根因是**模块文档与运行时实现互相矛盾**：`reserves_read.rs` / `library_room_read.rs` 的文档早就写明这两个 selector“**deliberately not registered** as a roaming selector”，但 `api/runtime.rs` 的两个 `prepare_*` 仍在调用 `info.additional_roaming(...)`，`info_session.rs` 里也确实登记着两条分支。参考实现里 `"id"` / `"cab"` **不是漫游选择器而是过期恢复策略**——`core.ts` 的 `roam` 对它们走的是**校园身份登录**；真正取数据的路径是绝对 WebVPN URL（`RESERVES_LIB_SEARCH`、`LIBRARY_ROOM_BOOKING_*_URL`），映射根就是本模块自己的映射常量。本引擎刻意不实现第二次校园登录，所以那条恢复路径**按其定义不可达**，登记成选择器只会让每次读先失败一次。修复：两个 `prepare_*` 改为校验 INFO 会话属于同一 user 且已证明后，直接用本模块的固定映射常量经 `try_with_transport` 构造适配器；`info_session.rs` 删掉那两条分支（一条被回答的分支就是“把身份登录应用 id 当漫游目标”的唯一入口）；两条“硬编码名单”式自证测试改成断言**允许名单自己的回答**（原始校园 URL 必须被拒），第一版测试用已映射的同源 URL 会被同源透传放行而掩盖缺陷，已改正。账号绑定、映射收窄、按适配器自己的过期分类**一条都没有放宽**。本批**只更新 Shuimuli 文档**（该清单的这一条），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行，也没有新增 selector、映射、主机、服务或认证方式；改动全在既有 Rust 引擎模块内，`docs/api-surface-baseline.json` 的公开条目不变，两个域在 App 侧的投影行（`reserves` / `library_room`）**不需要改**：它们的“会话过期就是 INFO/WebVPN 会话过期、没有第二套登录”这条结论本来就没变，本批修的是引擎侧多走的那一次握手。**线上可用性仍待验证**：改动的效果只是“少发一次被拒的握手”，必须由用户在自己的交互终端重跑第 22 批的脚本才能把这两项从 failed 翻成 passed；本轮未执行真实账号登录，也未对任何真实账号发起写操作。

- 第 27 批（2026-10-01，文档记录图书馆预约记录多读一次主页、以及 INFO 目录降级被验收误判为失败的两处修复）：`run-20261001T035220Z-4b109a187c3c4b8781509f5d967645aa` 里 `library_reservations` 与 `info_catalog` 各暴露一个层次不同的问题。**其一，预约记录读少了参考实现里那次主页读。** 事件序列 1515–1568 显示：`/home/web/f_second` 302（`cookie_updated: true`）→ 302 → 200/**30354 字节**，随后会话被判为 `authenticated→anonymous`；重新建立会话后（200，**46485 字节**）再次 302 → 302 → 200，**同样是 30354 字节**，然后再次 `authenticated→anonymous`、`business_read_failure`、`case_finished outcome=failed reason=session`。同一个 46485 字节的页面正是通过了的 `library_session` 用例唯一那次请求。参考库的 `getBookingRecords`（`library.ts:300-334`）在取 `LIBRARY_BOOK_RECORD_URL` **之前**先 `await getAccessToken(helper)`，而 `getAccessToken`（`library.ts:255-274`）就是一次 `LIBRARY_HOME_URL`（即 `/home/web/f_second`）读——本引擎的 `read_booking_records` 跳过了这一步，于是一张刚完成 WebVPN 交接、尚未访问目标站主页的映射会话上，预约路由被两次重定向后返回约 30 KiB 页面，读取器只能判成登录页，一份本来可读的列表变成了会话错误。两次 30354 字节完全一致，说明这不是瞬时故障。修复：`read_booking_records` 先读主页取 token 再 `drop`，然后才读预约路由；预约路由本身不带 token，主页读只是为了让映射会话绑定到图书馆目标，token **不存储、不返回、不重用**，在本次调用内即丢弃，不进 DTO 也不进日志；`load_reservations` 无需改动。回归测试把两条既有用例改成两次请求的形状（并断言第二次请求**不含** token），另加一条"主页无 token 时一次就停、诊断码 `library_booking_token`、不发第二次请求"——「读不到 token」绝不能看起来像「没有预约」。**其二，INFO 栏目目录的 404 是引擎明文声明的降级，验收却把它当成客户端失败。** `business_stage=info_catalog_sources` 200（11154 字节）、`info_catalog_channels` **404**（1443 字节）、回退的最新新闻页 200/68957 字节，最终 `reason=validation_news_catalog_partial`。两个路径常量与参考的 `NEWS_SOURCE_LIST_URL` / `NEWS_CHANNEL_LIST_URL` 逐字节相同，而参考的 `getNewsChannelList`（`news.ts:157`）**没有 404 回退**——这条栏目路由在现行线上服务上确实已经不存在。引擎的处理是有意为之的降级（保留已证实的 live 来源，栏目只取刚从新闻页观察到的 id，`status="partial"` + `channel_error`，SDK 侧对应 `NewsCatalogCoverage::Partial`），但只读验收把它映射成了硬失败。修复：`info_catalog` 分支先守 `source == "live" && !sources.is_empty()`（来源目录是调用方真正据以筛选的那一半，缺了就是失败 `validation_news_catalog_empty`），再对 `partial` + `channel_error` 返回 `Outcome::Skipped("validation_news_catalog_partial")`——**未验证**（退出码 3），既不说成客户端故障、也不声称拿到完整目录；该码早已登记在原因码词表里，所以审计日志与词汇表测试都接受它。新增两条夹具测试覆盖这两条分支。**顺带**把 `prepare_reserves_adapter`、`prepare_library_room_adapter`、`establish_info_and_library_fresh` 三处仍在 `Url::parse(<硬编码整串>)` 的适配器统一成同批其它六个 `prepare_*` 的形状（取 INFO 适配器自己的 WebVPN origin，只覆盖 path），使 Cookie/交接边界保持单一。本批**只更新两份仓库文档**（本清单这一条与 SDK 计划 §76），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行，也没有新增 selector、映射、主机、服务或认证方式；App 侧投影行不变，`docs/api-surface-baseline.json` 的公开条目不变。**线上可用性仍待验证**：第一项的判定依据是主证据（同一 30354 字节页面重复出现、以及通过了的 `library_session` 那次 46485 字节主页读），第二项依据是 404 状态码与引擎自己的降级契约；两项都必须由用户在自己的交互终端重跑第 22 批的脚本、让 `library_reservations` 与 `info_catalog` 在真实账号下重跑之后才能标成已验证。本轮未执行真实账号登录，也未对任何真实账号发起写操作。

- 第 28 批（2026-10-01，文档查清并写定 App 侧双桥接的归属，纠正一处陈旧的 pin 记录）：本轮起因是"Flutter 侧构建的到底是哪一个引擎"这个问题一直没被书面回答。逐项核对后的结论是 **App 里同时存在两座互不相干的 Rust 桥**，把它们混为一谈正是"看起来被卡住"的来源。**其一，SDK 桥**：`pubspec.yaml` 把 `tsinghua_kit` 钉在公开仓库的 `d8db9765935bf90928bf8a5d72824aba8dfe53fe`（短号 `d8db976`，版本 `0.2.0-alpha.1`，`pubspec.lock` 解析到同一 SHA），`package:tsinghua_kit/*.dart` 就是该 checkout 自己的 `lib/`（在 pub 缓存 `~/.pub-cache/git/TsinghuaKit-d8db976…/`），它自带生成绑定、并按自己的 `ioDirectory: 'rust/target/release/'` 加载自己的 dylib，Shuimuli 不为它提供任何东西。**其二，App 桥**：`flutter_rust_bridge.yaml` 的 `rust_root: .local/tsinghua-kit-source/rust/` 与 `dart_output: lib/src/rust` 说明 `lib/src/rust/`（`frb_generated.dart`、`api/runtime.dart`、`api/{academic,campus,experience,service_catalog,thos}.dart`、`{campus_card_read,library_read,webvpn_identity,cache}.dart`）是**为旧 `CampusRuntime` FFI 生成的 Shuimuli 自己的绑定**，`frb_generated.dart` 里的 `ioDirectory: '.local/tsinghua-kit-source/rust/target/release/'` 属于它，`lib/main.dart:11` 的 `RustLib.init()` 也属于它。**关键结论：那座 vendored 树必须停在最后一个拆分前版本，不能同步到 `main`。** `6275bbe`（"refactor: split public SDK from protocol engine"，2026-09-26）把 `rust/src/api` 从公开仓库删掉、换成 `rust/src/{sdk_api.rs,lib.rs,frb_generated.rs}` 与 `rust/crates/`，`rust_input: crate::api` 在 `main` 上已经没有对应模块可生成；而 `46b4461`（"fix: regenerate TsinghuaKit bridge artifacts"，2026-09-24）是仍带拆分前布局的**最后一个**版本（已核实：`6275bbe` 不含 `rust/src/api/mod.rs`，删除它的正是 `6275bbe` 自己，且 `46b4461` 是 `6275bbe` 的祖先、也就是 `main` 的祖先），vendored 树正停在它上面（工作区干净）。因此本轮**刻意不执行**"把 `.local/tsinghua-kit-source` 同步到 `main`"：那会删掉 App 桥赖以生成与构建的整个 `rust/src/api` 面，在 SDK 路由切换完成之前直接把在线运行的 legacy 运行时打断。App 桥的重新生成只在把 vendored 树推过 `6275bbe`、并把 `rust_input` 指到新的 legacy 表面模块之后才可行——而那一步与"完成路由切换、删除 `FrbCampusRuntimeGateway`"是同一件事（本清单"切换前必须完成"第 2 条）。配套记录：vendored 树整棵被 git 忽略、`rust/target/` 也在其 `.gitignore` 里，所以一份新 checkout 在跑过 `cargo build --manifest-path rust/Cargo.toml --release` 之前没有 `libtsinghua_kit.dylib`，这解释了"树是完整的但 `flutter run` 仍可能加载失败"。**顺带纠正一处陈旧的书面记录**：`docs/tsinghua-kit-extraction.md` 一直写着 pin 是 `7d28a586…`，而 `pubspec.yaml` / `pubspec.lock` 实际钉的是 `d8db976`；本轮把该文档的 pin、双桥接归属、vendored 树为何停在拆分前、以及上面那条 dylib 构建命令一并写实（该文档原先"不要在 Shuimuli 根目录跑 codegen"的告诫保留，并说明原因已从"绑定描述旧 App 桥"改为"那是另一座桥、另一套布局、另一份输出"）。本批**只更新两份 Shuimuli 文档**（本清单这一条与 `tsinghua-kit-extraction.md`），没有新增 App 代码、没有改动 `pubspec.yaml`、没有新增文案行，也没有新增 selector、映射、主机、服务或认证方式；`lib/` 与 `lib/src/rust/` 一个字节未动（生成的桥接文件不手工编辑），SDK 仓库本轮只更新了 `docs/api-refactor-plan.md` §76 的测试结果段。本轮未执行真实账号登录或学校服务请求，也未对任何真实账号发起写操作。**仍然待验证**：`identity_session` 及其下游（含本批提到的 `library_reservations`、`info_catalog`）都必须由用户在自己的交互终端重跑第 22 批的脚本之后才能标成已验证；本批只回答"哪座桥由谁服务"，不构成任何线上验证结论。
