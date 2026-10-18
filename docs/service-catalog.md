# Shuimuli 服务目录模型

这份文档记录 Rust 服务目录的边界、审计结论和接入约定。模型实现位于 [`rust/src/service_catalog.rs`](../rust/src/service_catalog.rs)，桥接 DTO 位于 [`rust/src/api/service_catalog.rs`](../rust/src/api/service_catalog.rs)，Flutter 入口由 FRB 生成在 [`lib/src/rust/api/service_catalog.dart`](../lib/src/rust/api/service_catalog.dart)。

## 审计结论

当前后端已经有两种不同含义的“服务”概念：

- [`protocol.rs`](../rust/src/protocol.rs) 的 `ServiceId` 是会话绑定 ID。它服务于 ticket、CSRF、认证状态机和 session registry，目前只有 Identity、Learn、Registrar、Info、Usereg、Tunet 六个值。给它直接增加图书馆或校园卡会扩大现有穷举分支，并把“能否绑定会话”和“是否应该出现在服务网格”混在一起。
- [`services.rs`](../rust/src/services.rs) 的 `CampusDataSource` 是课程、日程、待办和 overview 的数据源边界；其中的 `services` 只表示 overview 分区错误。Flutter 的 `ServiceItem` 是这个目录的安全展示模型，不包含演示服务、本地伪造 capability 或运行时会话数据。

因此目录使用自己的 `CatalogServiceId`。它描述应用可以展示和编排的服务，由小型适配层把需要会话的 ID 映射到 `protocol::ServiceId`。图书馆和校园卡在统一认证后可以建立各自的服务会话，只有 Rust 返回相应 proof 后才会显示 `available`。

## 模型边界

`ServiceDefinition` 只包含稳定的产品元数据：

| 字段 | 含义 |
| --- | --- |
| `id` | 不随 UI 文案变化的目录 ID，例如 `library`、`campus_card` |
| `category` | 用于导航和筛选的稳定分类 |
| `presentation.display_name` | 当前默认显示名；国际化优先使用同结构中的 `display_name_key` |
| `presentation.icon_key` | 语义图标 key，由 Flutter/Forui 自己映射为图标 |
| `capabilities` | 服务可以提供的读取、写入或动作能力，以及每个能力的认证要求 |
| `default_availability` | 没有运行时覆盖时的初始状态 |
| `visible_by_default` | 是否出现在常规服务网格；统一认证属于基础设施，默认隐藏 |

`ServiceCatalogEntry` 在定义上增加一个 `ServiceAvailability`，并为条目声明安全的 `ServiceAuthenticationSource`。Rust 的服务编排层在成功探测、登录状态变化或适配器失败后可以调用 `set_availability` 更新状态。无 runtime 时，`list_service_catalog()` 返回标准目录；应用实际使用 opaque `CampusRuntime::service_catalog()`，因此 Learn、Registrar 和 Identity 的状态来自同一个会话注册表，而不是静态默认值。状态值是有限且稳定的：

| 状态 | 含义 |
| --- | --- |
| `unknown` | 还没有可靠的运行时判断 |
| `available` | 当前可以执行已声明的能力 |
| `requires_authentication` | 需要完成认证 |
| `requires_service_session` | 统一认证可复用，但还需要目标服务自己的 handoff/session proof |
| `requires_independent_login` | 需要独立的服务账号或网络登录 |
| `requires_second_factor` | 认证流程正在等待二次验证 |
| `degraded` | 服务仍可使用，但只有部分能力可靠 |
| `unavailable` | 已配置但当前不可用 |
| `not_configured` | 当前构建没有该服务的适配器或部署配置；完成统一认证不会自动改变此状态 |

`degraded` 和 `available` 的 `is_usable()` 为真；其他状态都不能被 Flutter 当成可用数据源。状态是服务条目的粗粒度状态，不逐项证明每个 capability 都已有实现；只有已验证的能力才可由组合层启用，部分能力未完成时应保持 `degraded` 或继续禁用对应能力。Flutter 还会用服务 ID 与 capability owner 矩阵过滤桥接数据，未知服务、基础设施条目和未列入标准目录的 capability 不会生成卡片、详情行或 action。错误详情、重试策略和协议分类仍属于各服务 adapter，不进入目录状态字符串。

## 当前标准目录

标准目录保持固定顺序，默认状态和可见性如下：

| ID | 分类 | 默认显示名 | 图标 key | 默认状态 | 默认可见 |
| --- | --- | --- | --- | --- | --- |
| `identity` | identity | 统一认证 | `shield_person` | `unknown` | 否 |
| `learn` | learning | 网络学堂 | `menu_book` | `requires_authentication` | 是 |
| `registrar` | academic | 教务系统 | `school` | `requires_authentication` | 是 |
| `info` | information | 信息门户 | `article` | `requires_service_session` | 是 |
| `usereg` | network | 网络自助 | `manage_accounts` | `requires_independent_login` | 是 |
| `tunet` | network | 校园网 | `wifi` | `requires_independent_login` | 是 |
| `library` | library | 图书馆 | `local_library` | `requires_service_session` | 是 |
| `campus_card` | campus_card | 校园卡 | `credit_card` | `requires_service_session` | 是 |

当前目录声明的 capability 与 `STANDARD_SERVICE_DEFINITIONS` 一致：

| ID | Capability keys |
| --- | --- |
| `identity` | `authenticate` |
| `learn` | `refresh`, `read_courses`, `read_schedule`, `read_assignments` |
| `registrar` | `refresh`, `read_courses`, `read_schedule`, `read_grades` |
| `info` | `refresh`, `read_announcements` |
| `usereg` | `refresh`, `read_network_account`, `read_network_balance`, `manage_online_devices` |
| `tunet` | `refresh`, `read_network_status`, `connect_network`, `disconnect_network` |
| `library` | `refresh`, `read_library_areas`, `read_library_seats`, `read_library_socket_status` |
| `campus_card` | `refresh`, `read_card_balance`, `read_card_transactions` |

这些 capability 是产品语义，不是接口名，也不暗示某个旧客户端的请求路径仍然有效。目录桥接会返回它们的 metadata，但不会把 metadata 当作实现证明。

Rust 的 `ServiceCapability` 枚举中，以下成员目前没有出现在任何标准服务定义中，因此 Flutter 也不会把它们当作隐含能力：`browse_portal`、`manage_trusted_devices`、`search_library`、`read_library_account`、`read_library_loans`、`read_library_fines`。`read_exams` 已进入 Registrar 标准目录，但只在 Registrar session proof 下广告，并绑定独立的考试 action、严格本科页面 parser 和本地 runtime fixture。Rust 将来如果广告新的 capability，必须先补齐对应 runtime action、响应 proof、Flutter route 和本地 fixture；旧 Flutter 版本会安全忽略它，而不是显示一个没有执行路径的按钮。

## 当前适配器证据

下表中的“已验证”表示 Rust 请求边界、解析器或 fixture 已覆盖；不表示已用真实账号完成线上验证。未验证的 capability 不应因所属服务的默认状态为 `requires_authentication` 而被当作可用。

| ID | 已有适配器证据 | 仍未验证或未接入 |
| --- | --- | --- |
| `identity` | 登录页、二次认证和可选信任设备流程 | 无；目录的 `authenticate` 仍由运行时状态决定 |
| `learn` | roaming、CSRF、课程、作业/待办读取，以及独立的课程公告列表 adapter；Learn-only runtime 在 Registrar 未建立时也使用真实 todo source | `read_schedule` 没有 Learn 专属读取器；公告 adapter 尚未加入标准 service catalog 或 Flutter bridge |
| `registrar` | `read_schedule` 的 JSONP 课表、`read_grades` 的 HTML 报告，以及 `read_exams` 的已验证本科 `/jxmh.do?url=%2Fjxmh.do&m=bks_ksSearch` 页面，均复用独立 Registrar Cookie session 并映射为安全 runtime bridge DTO | 成绩和考试仍只有 fixture/parser、runtime 与 bridge 测试，尚未用真实账号线上验证；`read_courses` 由 Learn 数据源提供，不是 Registrar 课程适配器；考试页面没有已确认的日期筛选语义，非空日期参数 fail closed，研究生和旧 JSONP 继续禁用 |
| `info` | INFO portal handoff、roaming URL 解析、新闻列表/搜索/详情的严格 response proof，以及 Flutter read bridge | 新闻写操作、来源/频道订阅和文件下载未接入 |
| `usereg` | 验证码、登录、CSRF、home session proof、账户/余额/设备请求和 Flutter read bridge | 其他写操作未接入 |
| `tunet` | challenge、状态、登录和注销 profile/decoder | 无目录 capability 缺口；真实账号尚未验证 |
| `library` | INFO/WebVPN additional roaming、共享 Cookie transport、区域树/日期段/座位和独立 Socket 状态严格读取，以及 Flutter bridge | 图书搜索、借阅、费用、预约写操作未接入 |
| `campus_card` | 卡片独立 SSO、共享 Cookie transport、`getUserInfoFromToken` proof、账户/流水严格读取和 Flutter bridge | 充值、挂失、二维码及其他写操作未接入 |

`read_announcements` 目前仍只属于 INFO 的产品目录能力，并由 `CampusRuntime::load_info_news()` 执行真实列表请求；Learn 的 Rust live source 另有独立课程公告 adapter，但它尚未被产品目录或 Flutter bridge 广告，因此不会被误认为 INFO 新闻。Learn-only runtime 在 Learn proof 完成后即可持有课程和作业 source，Registrar proof 只在组合 overview 或教务读取时追加。`registrar_academic` 已注册到 crate 并重新导出；`CampusRuntime::load_grades()` 只在完成统一认证、学习平台 roaming、CSRF 和 Registrar session proof 后执行成绩 GET，并通过 `CampusGradeReportDto` 暴露课程级清洗结果。FRB service catalog bridge 只暴露 capability metadata；动作由同一 opaque runtime 的高层方法执行。

每个能力还带有四项稳定元数据：

| 元数据 | 取值 | 用途 |
| --- | --- | --- |
| `key` | 如 `read_card_balance` | capability 的持久化和 bridge key |
| `display_name_key` | 如 `service_capability.read_card_balance` | UI 本地化标签 |
| `access` | `read`、`write`、`action` | 页面决定只读展示、提交变更还是执行动作 |
| `authentication` | `anonymous`、`identity_session`、`service_session`、`identity_and_service_session` | Rust 编排层选择认证前置条件 |

这些元数据只表达能力和策略，不表达服务 URL、表单字段、cookie 名称、ticket 内容或 HTML 选择器。

## Flutter 边界与安全约束

这个模型没有 URL、Cookie、ticket、CSRF、密码、challenge、原始响应或 HTML 字段，也没有把请求计划塞进目录对象。`display_name`、翻译 key、icon key、能力 key 和有限状态都可以安全地转成 bridge DTO；Flutter 只负责展示、导航和触发高层动作。

Flutter 不应根据 `icon_key` 拼接 URL 或直接调用服务，也不应把 capability key 当成路由。Rust 端应继续负责 HTTP、session、协议解析、数据清洗和错误归类；页面只接收稳定结果或稳定的用户可见错误。

## Flutter bridge 接入

Rust bridge 通过无参数的 `list_service_catalog()` 暴露标准目录；应用页面通过 `CampusRuntime::service_catalog()` 获取当前会话状态。两种入口都只返回服务 ID、分类、展示 metadata、有限状态、认证来源和能力 metadata；crate 根使用带模块前缀的重新导出，避免和现有 `protocol::ServiceId` / 根部 `ServiceId` 冲突：

```rust
pub use service_catalog::{
    AuthenticationRequirement, CapabilityAccess, CatalogServiceId,
    ServiceAvailability, ServiceCapabilities, ServiceCapability,
    ServiceCapabilityMetadata, ServiceCatalog, ServiceCatalogEntry,
    ServiceCategory, ServiceDefinition, ServicePresentation,
    ALL_CATALOG_SERVICE_IDS, STANDARD_SERVICE_DEFINITIONS,
};
```

Rust 内部适配层继续做显式映射。Library 和 CampusCard 已拥有独立的 service handoff/session proof；它们的 `ServiceId` 仍只在现有 session registry 中使用，不把协议细节暴露给 Flutter。Registrar grades profile/parser 由 `CampusLiveDataSource::list_grades()` 接到已有的 Registrar Cookie-aware transport，再由 runtime 映射为清洗后的成绩 DTO；`CampusRuntime` 内的 session registry、transport、request plan 和原始 HTML 仍不会进入 Flutter。

Flutter 组合层通过 [`lib/data/service_catalog_repository.dart`](../lib/data/service_catalog_repository.dart) 调用生成函数，再转换成 `ServiceItem`。这个 repository 不发起 HTTP；它保留 bridge 返回的 capability metadata，只把标准目录中明确可见的服务转换成卡片，并在空目录或缺少运行时 availability 时返回错误。服务页不能补入演示卡片，也不能用本地状态替代服务请求。

当 Identity 已经 authenticated、但 Learn 或 Registrar 的 downstream handoff 在登录期间暂时失败时，`CampusRuntime::establish_service_session(service)` 会在 Rust 内取回当前 identity session 的绑定票据，复用原有 Cookie transport，再次执行 Learn CSRF/Registrar proof。它不会要求用户重复统一认证，也不会把票据或 CSRF 交给 Flutter。Flutter 的服务详情页通过“使用统一认证建立会话”触发这个高层动作，成功后刷新概览和目录；如果概览数据本身失败，authenticated shell 仍保留“服务”导航，使用户可以执行这次恢复。

独立登录边界由服务自己的动作处理：macOS 当前接入 TUNet 的 Rust 登录和账号密码表单，USEREG 接入验证码、页面 CSRF、home proof 和读操作。Info、图书馆和校园卡在统一认证成功后仍必须分别完成服务 handoff 和响应 proof；因此运行时会在 identity 已认证而这些 proof 不存在时显示 `requires_service_session`，proof 成功后才显示 `available`。任何已建立服务的读取失败都会清除对应 proof，目录回到需要重新建立会话的状态。

## Runtime action 与 proof 对照

目录只保留已经有同名高层 Rust action 和可验证 session 边界的能力。Flutter 的详情页只生成这些 capability 的按钮，按钮最终由同一 `CampusRuntime` 执行：

| 服务 | capability | Rust action | 建立/读取 proof |
| --- | --- | --- | --- |
| Learn | `read_courses`, `read_schedule`, `read_assignments`, `refresh` | `load_overview` | Learn roaming 页面、CSRF，以及当前学期 ID 与学期列表一致性校验；Rust Learn-only source 不依赖 Registrar proof |
| Registrar | `read_courses`, `read_schedule`, `read_grades`, `refresh` | `load_overview`, `load_grades` | Registrar ticket handoff 后的日历 JSONP proof；成绩请求另有独立 HTML 表格 proof |
| INFO | `read_announcements`, `refresh` | `load_info_news`, `search_info_news`, `load_info_news_detail` | WebVPN/INFO handoff 后新闻列表 wrapper proof |
| 图书馆 | `read_library_areas`, `read_library_seats`, `read_library_socket_status`, `refresh` | `load_library_area_tree`, `load_library_day_segments`, `load_library_seats`, `load_library_socket_status` | additional roaming 后区域树 proof；Socket action 另执行独立 GET 并校验顶层数组和每条 `seatId`/`status` |
| 校园卡 | `read_card_balance`, `read_card_transactions`, `refresh` | `load_campus_card_account`, `load_campus_card_transactions` | 卡片 SSO 后 `getUserInfoFromToken` 与账号绑定 proof |
| TUNet | `read_network_status`, `connect_network`, `disconnect_network`, `refresh` | `load_tunet_status`, `login_tunet`, `disconnect_tunet` | challenge/login 后明确 online/offline status proof |
| USEREG | `read_network_account`, `read_network_balance`, `manage_online_devices`, `refresh` | `load_usereg_account`, `load_usereg_balance`, `load_usereg_devices`, `disconnect_usereg_device` | captcha/登录后 home 非登录页 proof |

## Flutter capability、route 与页面反向审计

下面的表是 Flutter 组合层的反向审计结果。`capability` 必须先出现在 Rust runtime catalog，详情 mapper 才能生成对应 action；`route` 再把 action 送到 `lib/app.dart` 中的具体页面或真实 Rust gateway。表中的空结果只能在该 gateway 已经成功返回并给出合法空集合 proof 后显示。

| 服务 | capability | `CampusServiceActionRoute` | Flutter 页面/请求入口 | 成功 proof |
| --- | --- | --- | --- | --- |
| Learn | `refresh`, `read_courses`, `read_schedule` | `refresh` / `overview` | 概览数据 action dialog；`CampusRuntimeGateway.loadOverview` | Learn 学期、课程/课表与分区状态来自 live response |
| Learn | `read_assignments` | `overview` | 作业 action dialog；组合 overview 使用同一 `loadOverview` 的 todos 分区 | Learn 作业请求完成且分区错误为空；provider failure 保留为错误而不是空 todo |
| Registrar | `refresh`, `read_courses`, `read_schedule` | `refresh` / `overview` | 概览数据 action dialog；同一 runtime 的课表/课程读取 | Registrar 日历 JSONP proof；课程读取沿用已验证 overview 数据源 |
| Registrar | `read_grades` | `grades` | 成绩 action dialog；`CampusRuntimeGateway.loadGrades` | 成绩报告响应和课程行解析成功 |
| INFO | `refresh`, `read_announcements` | `refresh` / `infoNews` | INFO 新闻 dialog；列表、搜索和详情分别走 INFO gateway | 新闻列表/detail wrapper proof |
| USEREG | `refresh`, `read_network_account`, `read_network_balance`, `manage_online_devices` | `refresh` / `useregAccount` / `useregBalance` / `useregDevices` | 网络自助账户、余额和在线设备 dialogs | home session proof；设备断开后重新读取列表确认 |
| TUNet | `refresh`, `read_network_status`, `connect_network`, `disconnect_network` | `refresh` / `tunetStatus` / `tunetLogin` / `tunetDisconnect` | 校园网登录、状态和断开 dialogs | challenge/login 后明确 online/offline 状态；断开后明确 offline |
| 图书馆 | `refresh`, `read_library_areas`, `read_library_seats`, `read_library_socket_status` | `refresh` / `libraryAreas` / `librarySeats` / `librarySocketStatus` | 区域读取 dialog、座位查询 dialog、插座状态 dialog | 区域树、时间段、座位和独立 Socket 响应分别通过 Rust parser proof；合法 `[]` 只显示已确认的空结果，失败保留为错误 |
| 校园卡 | `refresh`, `read_card_balance`, `read_card_transactions` | `refresh` / `cardBalance` / `cardTransactions` | 账户和流水 dialogs | 卡片 SSO 后账号 proof；流水日期窗口响应成功 |

`authenticate`、`second_factor`、`establish_identity_session` 和 `login_service` 是会话生命周期动作，不会作为其他服务的隐含 capability 出现在“可用功能”列表中。前两者只为统一认证所属的 Identity、Learn、Registrar 状态提供入口；`establish_identity_session` 只为共享统一认证但缺目标服务 proof 的服务提供入口；`login_service` 只为 USEREG/TUNet 的独立登录边界提供入口。详情页没有真实 action callback 时会隐藏所有 action 按钮，避免把只读预览变成未接线入口。

Flutter 的详情 mapper 会读取 bridge 的 `display_name_key`、`access` 和 `authentication` metadata。对于旧的 key-only 本地 fixture，它只使用同一份已审计的 owner fallback；例如 `refresh` 在 Learn、Registrar、INFO、图书馆和校园卡显示为“需统一认证与服务会话”，在 USEREG/TUNet 显示为“需服务会话”。它不会从本地 checkbox、空数组或按钮点击结果推断成功。

当前 macOS bridge 的默认学期模式是 `auto`。登录后 Rust 使用已认证的 Learn Cookie 请求 current/next semester 和角色学期列表，只有两者返回的当前 ID 一致时才构造课程数据源；显式传入的学期也必须出现在实时学期列表中。这样不会把 `2026-fall` 之类的历史硬编码当成当前生产 ID。

## 验证

该文件只依赖 Rust 标准库，仍然可以单独运行自己的单元测试：

```bash
rustfmt --edition 2024 --check rust/src/service_catalog.rs
rustc --edition 2024 --test rust/src/service_catalog.rs -o /tmp/shuimuli-service-catalog-tests
/tmp/shuimuli-service-catalog-tests
```

由于模块已经通过 `lib.rs` 声明，普通的 `cargo test --manifest-path rust/Cargo.toml` 会收集这些测试；bridge DTO 的修改后应重新运行 `flutter_rust_bridge_codegen generate`，再运行 Flutter analyzer 和 tests。

本轮 Flutter 反向审计使用本地生成 DTO 和 map fixture 验证：

```bash
flutter analyze
flutter test --no-pub
```

测试覆盖标准服务 capability 与 route 的完整矩阵、Rust 枚举中未广告能力的负向过滤、bridge metadata 保留、基础设施/未知服务隐藏，以及没有 action runtime 时不显示按钮。测试不执行真实认证，也不包含密码、验证码、Cookie、ticket、CSRF 或个人数据。
