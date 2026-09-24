# THYou

THYou 是面向清华校园生活的跨平台工作台。Flutter 负责界面与交互，Rust 负责协议请求、数据清洗、聚合和本地业务规则；两层之间通过 `flutter_rust_bridge` 的生成绑定连接。

当前仓库包含第一条可运行的概览垂直切片：统一认证登录、可继续的二次认证、响应式概览页、课程/待办/校园服务卡片、加载与空状态，以及由 Rust runtime 持有的 live 数据源边界。真实校园服务的协议细节不会泄漏到 Flutter 页面。

## 目录

```text
lib/
  core/                 自制设计系统、主题令牌和响应式组件
  features/             按业务能力组织的 Flutter 页面
  features/auth/        登录和二次认证页面
  state/                Riverpod 异步状态与 repository 注入边界
  data/                 Flutter 视图模型 repository 和 Rust runtime wrapper
  src/rust/             flutter_rust_bridge 生成的 Dart 绑定
rust/
  src/domain.rs         课程、日程、待办和概览模型
  src/protocol.rs       跨服务会话、票据、角色和学段模型
  src/identity.rs       统一认证 profile 与二次认证 wire 模型
  src/identity_client.rs 统一认证请求计划、页面证据和失效页分类
  src/identity_session.rs 统一认证 Cookie 登录、二次认证、信任设备与 session handoff
  src/learn.rs          网络学堂学生/教师路由 profile
  src/learn_client.rs   网络学堂 CSRF、课程 JSON 和 HTTP 200 失效页映射
  src/learn_session.rs 统一认证 ticket 到网络学堂 roaming 的 session handoff
  src/registrar.rs      教务本科/研究生路由与 28 天课表分块
  src/registrar_client.rs ALL_ZHJW、教务登录和课表 JSONP client
  src/registrar_session.rs Learn → Registrar ticket handoff 与 session proof
  src/campus_live.rs    网络学堂/教务 live 数据源组合和领域映射
  src/info.rs           INFO 服务跳转请求与 opaque WebVPN URL
  src/info_client.rs    INFO 请求执行与 HTTP 200 登录页分类
  src/usereg.rs         USEREG 验证码、登录、设备和认证表单 profile
  src/usereg_client.rs  USEREG 请求执行、CSRF 提取和响应分类
  src/tunet.rs          TUNet auth4/auth6 profile 与响应解码边界
  src/tunet_client.rs   TUNet 请求执行、challenge/status 和 digest 边界
  src/service_catalog.rs Rust 服务目录、能力元数据和安全可用性状态
  src/identity_execution.rs 统一认证 Cookie transport 执行边界
  src/session.rs        按服务隔离的 session state machine 与脱敏快照
  src/cache.rs          带 schema/service envelope 的原子 JSON 缓存
  src/services.rs       可替换的数据源 trait 与内存实现
  src/transport.rs      Cookie-aware HTTP、表单、JSON 和 JSONP transport
  src/api/              面向 Flutter 的窄桥接 API
rust_builder/           Cargokit 跨平台构建插件
docs/                   协议、许可证和架构记录
```

## 本地开发

环境要求：Flutter 3.44.4 及以上、Dart 3.12.2 及以上、Rust stable 1.85 及以上。项目目标平台为 Android、iOS、macOS、Windows 和 Linux。

```bash
flutter pub get
cargo install --locked flutter_rust_bridge_codegen@2.13.0
flutter_rust_bridge_codegen generate
cargo fmt --manifest-path rust/Cargo.toml --all
flutter run -d macos
```

当前 macOS debug 构建和运行已在本机验证。Android 根工程使用 Flutter 3.44.4 对应的 AGP 9.0.1、Gradle 9.1.0 和 Kotlin 2.3.20；Rust plugin module 已对齐到 AGP 9.0.1 和 Java 17。Android debug APK 已在 NDK `28.2.13676358` 和四个 Android Rust target（armv7、arm64、x86_64、i686）上验证。构建时请让 Gradle 使用 JDK 17 或其他受当前 Gradle 支持的版本；本机的 Java 26 会导致 Gradle 报 `Unsupported class file major version 70`。

```bash
JAVA_HOME=/path/to/jdk-17 flutter build apk --debug
```

Rust 层可以独立验证：

```bash
cargo fmt --manifest-path rust/Cargo.toml --all -- --check
cargo test --manifest-path rust/Cargo.toml --locked --all-targets
cargo clippy --manifest-path rust/Cargo.toml --locked --all-targets --all-features -- -D warnings
```

ForUI 采用与当前 Flutter stable/Dart SDK 兼容的最新稳定版 `0.25.0`。ForUI `0.26.0` 当前要求 Dart `>=3.13.0-0`，升级 Flutter SDK 后再执行 `flutter pub upgrade --major-versions`。`flutter_rust_bridge`、Rust bridge CLI 和 Rust runtime 固定在稳定版 `2.13.0`，生成器与 runtime 必须保持同版本。内部 `rust_builder` plugin 使用当前 SDK 可解析的 `ffigen 21.0.0`；`ffigen 22.0.0` 依赖的 code assets 链与 Flutter 3.44.4 的 SDK pinned `meta` 不兼容。

依赖审计显示 `intl 0.20.3` 虽然兼容当前 Dart SDK，但 Flutter 3.44.4 自带的 `flutter_localizations` 固定 `intl 0.20.2`，因此当前锁文件无法解析到 0.20.3。`flutter_riverpod 3.4.3`、`go_router 18.0.1`、`flutter_lints 6.0.0` 和 Rust 侧直接依赖已是当前 registry 可用的稳定版本；ForUI 0.26.0 和 flutter_rust_bridge 2.14 beta 要等 Flutter/Dart 或 bridge 稳定版升级后再评估。

概览页当前由 Rust-owned `CampusRuntime` 持有 Cookie、identity session、Learn/Registrar handoff 和 live resolver；Flutter 只通过 `CampusRuntimeGateway` 取得稳定状态 DTO 与 source-aware 概览 DTO。日期、时间和标识符在 bridge 中使用字符串表示，Flutter 页面不解析 HTML、Cookie、ticket、CSRF 或完整请求 URL。登录页会在 Rust 内部读取登录页公钥并完成 SM2 PKE wire password 转换，primary 登录需要二次认证时会保留同一个 Cookie session，Flutter 只负责选择验证方式、发送验证码和提交验证码。

facade 同时返回 `source`、`status` 和可选的 `sectionErrors`：`live`、`cache`、`demo` 用于来源追踪，`ready`、`stale`、`error` 用于判断是否可展示。Flutter repository 会保留 live/cache/demo、ready/stale 和分区错误语义，在 error、缺少数据或日期不一致时抛出数据源错误，不会静默填入演示数据。旧的 `load_overview` bridge endpoint 仍保留为显式 demo fixture，应用启动路径不再调用它。网络学堂作业列表由 Rust-owned `LearnTodoSource` 读取，并将待完成、已提交和已批改作业映射为带截止时间的待办；课程或待办请求失败时，其他分区仍可展示，失败分区显示可重试状态。概览缓存文件在 Rust 中按账号派生隔离 key，文件名不包含用户名。

概览异步生命周期由 `OverviewController` 管理，repository 通过 Riverpod provider 注入。桌面和移动端页面只接收 `OverviewData`，不会直接创建 Rust bridge 或 HTTP client。

Rust 请求层目前已经具备通用 GET query、POST form、POST JSON、Cookie jar 和严格 JSONP 解码。统一认证 bootstrap 会沿 WebVPN → OAuth → 动态 identity 登录页链路建立 Cookie session，并只读取一次带签名上下文的登录页；它把页面提供的 SM2 公钥直接交给 `IdentitySessionOrchestrator`，避免重复消费动态登录 URL。编排器把明文密码转换成 `04` 开头的未压缩 C1、C1C3C2 wire value，并且只有在 allowlist handoff 被页面、重定向、隐藏表单、受控脚本或 meta refresh 证实后才推进 Identity session；ticketless handoff 必须在同一 Cookie session 中实际 GET，不能从成功文案或普通 HTTP 200 伪造 ticket。`IdentityExecutionClient` 只接受短生命周期 wire password，避免把密码学和 transport 混在一起。二次认证支持 `FIND_APPROACHES`、`SEND_CODE`、`VERITY_CODE`、`VERITY_TOTP_CODE`，验证成功后还会跟随服务端 redirect 页面并再次检查 handoff；配置可选信任设备时，saveFinger 仍在同一个 Rust-owned Cookie session 中执行并只返回脱敏状态。

网络学堂 client 负责 roaming、角色路由、CSRF、课程 JSON 和 HTTP 200 失效页分类，`LearnSessionOrchestrator` 会在 identity ticket roaming 后只凭可靠 CSRF 证据推进网络学堂 session；`LearnTodoSource` 复用同一个 Cookie transport 和绑定的 Learn CSRF，按课程读取三个学生作业列表并解析截止时间；教务 client 负责 ALL_ZHJW ticket 交换、严格的裸文本/双引号 ticket 解析、独立登录、28 天课表窗口和 JSONP 映射，`RegistrarSessionOrchestrator` 只有在课表 JSONP 成功解码后才推进 Registrar session；INFO、USEREG 和 TUNet 分别保留自己的字段、路径、响应和摘要 profile。当前公开 Portal.js 的 token-keyed HMAC-MD5/srun_bx1 profile 已在 Rust 中实现；旧客户端的其他摘要约定保持显式不支持，不自动回退。INFO/USEREG execution client 已通过共享 transport 执行请求。`CampusLiveDataSource` 会把网络学堂课程 JSON、作业待办和教务 JSONP 课表聚合成 `CampusDataSource`，`CampusOverviewResolver` 已实现 live-first、日期校验、无错误完整响应的原子缓存写入以及 fresh/stale cache fallback。`SessionRegistry` 为每个 `ServiceId` 保存独立的认证状态，`SessionCoordinator` 提供统一的状态转换和 deadline 扫描；ticket/CSRF 绑定服务且快照只记录是否存在凭据，它们不持久化密码、cookie、ticket 或 CSRF。`CampusRuntime` 在完成 identity → Learn → Registrar 的 proof 后才创建 live resolver，并向 Flutter 隐藏底层错误细节。

## 设计约束

- 页面只依赖领域模型和 repository，不直接发 HTTP 请求或解析校园网站响应。
- 每个校园服务使用独立 adapter，先记录入口、认证流程、请求参数、响应样例和来源，再进入领域模型。
- 参考实现用于协议和交互研究。MPL-2.0/MIT/BSL/GPL 项目的代码和品牌素材按各自许可证处理；没有明确许可证的仓库只做行为参考，不复制代码。
- UI 文案保持短而可扫读；解释、协议差异和开发说明放在 `docs/`，不塞进产品页面。
- 生成的 bridge 文件标记为生成物，手写逻辑放在 `rust/src/api/` 和 Flutter 的 repository 层。


## 后端日志与终端真实验收

```bash
# 查看计划：不登录、不请求校园接口
./backend-check.command --plan

# 在自己的终端交互登录并顺序执行只读验收
./backend-check.command

# 只验证网络自助（含人工验证码）及校园网状态
./backend-check.command --network-only

# 校外普通网络：检查 WebVPN 等业务，校园网出口项保留为未验证
./backend-check.command --off-campus

# 只验证网上服务大厅「待我处理」及身份/门户/INFO 依赖
./backend-check.command --case thos_pending --plan
./backend-check.command --case thos_pending

# 新增的网上服务大厅全服务目录，只读完整分页
./backend-check.command --case thos_services --plan
./backend-check.command --case thos_services
```

`thos_pending` 读取本次完整的大厅待办分页并合并退回/需本人操作的在办事项；必须得到实时、完整结果才通过，报告仅保存数量。此定向计划不选择校园网出口或学堂作业，校内/校外均可使用；在自己的终端交互执行前先退出 App，保持一个真实账号验证进程。只读 `--plan` 和 `--status` 不建立 Runtime 或登录。

日志采用 tracing / tracing-subscriber / tracing-appender，按模块与级别记录脱敏事件。
默认真实报告位于 `.local/backend-check/run-*/report.json` 和 `report.md`。
密码、验证码、Cookie、票据及业务正文不进入日志；不接受管道凭据，不自动重登或执行支付、预约、断网等操作。
默认交互计划会询问网络自助账号、密码及图片验证码；`--network-only` 只选择网络自助四项、校园网两项及必要的统一认证/门户依赖，`--skip-usereg` 显式放弃网络自助交互并保留未验证状态。`--include-usereg` 用于把旧报告未选择的网络自助项目加入复验；有效数字学号会按 Reference 的第 5 位自动判断本科/研究生，`--graduate` 只在无法按该规则判断时提供研究生偏好；`--case` 可限定检查项及依赖。

`--off-campus` 由用户显式声明网络环境，在请求之前暂不探测 `tunet_status` 与 `tunet_local_status`，不等待校内 auth4 出口接口；其余选定业务继续真实验收。报告保存 `network_environment=off_campus` 和 `unverified/off_campus_network_unverified`，不把请求超时改成成功、已离线或已经解决；包含此未验证项的真实验收退出码为 3（若另有失败则为 1）。默认模式仍检查校园网出口；主动探测时使用 `--case tunet_status`，不能同时加 `--off-campus`。

`--retry-failed FILE` 保留旧 `skipped` 与新 `unverified` 项，不会让未实现、缺少样本或待交互项目从复验中消失。`--include-usereg` 可将旧报告未选择的网络自助项目加入定向计划，实际执行仍需要本机独立账号和图片验证码交互；不重跑此前通过的业务项，也不自动读取或猜测凭据。新报告的 `omitted_cases` 单独列出历史通过未重跑和未选择的目录项。研究生考试已接入当前学期的 `yjs_jxrl_all` 教学日历，仅取服务器明确标为考试的记录，不套用本科考试页。实现与验证边界见 [研究生考试和验收完整性](docs/graduate-exams-and-coverage-20260922.md)。

完整使用说明、日志配置、测试范围和中断边界：`docs/observability-and-terminal-check-20260918.md`。

## 离线凭证生命周期专项回归

```bash
# 只看计划，不登录
./backend-check.command --lifecycle --plan

# Rust + Flutter：只执行新增或失败项
./backend-check.command --lifecycle

# 区分当前源码与历史通过证据
./backend-check.command --lifecycle --status
```

该入口使用 loopback HTTP 和合成 Gateway，覆盖会话过期、保存凭证恢复、失败去重、二次认证导航、退出撤销及旧请求失效，不读取真实应用凭证。需要明确重验源码已变化的本地项时可加 `--current`；`--rust-only`、`--flutter-only` 用于定向检查。原终端真实只读验收保留，不能用它的新登录功能检查替代生命周期回归。

实现边界、测试矩阵与复验记录见 `docs/credential-lifecycle-repair-20260921.md`。


### 环境变量授权的只读验收

为非交互运行显式设置 `THYOU_USERNAME` / `THYOU_PASSWORD` 后，执行：

```bash
./backend-check.command --credentials-env --yes --case registrar_grades
```

也支持 `--retry-failed`。凭证不进入构建工具、源码或报告；需要二次认证时停止，不自动发送验证码。默认交互方式保持不变。设备信任和校园卡目标密码分别需要 `--trust-device`、`--allow-target-password` 的额外授权。详细说明见 `docs/observability-and-terminal-check-20260918.md`。

## 即用体验与首页定制

首页采用账号绑定的缓存先显示、受控更新和常用服务摘要；支持模块排序、常用服务、紧凑布局及自动加载偏好。主导航按需挂载并保留状态，读取请求可合并与按优先级调度。架构、边界和测试方法见 [体验优化说明](docs/experience-optimization-20260921.md)。

新增体验回归：`python3 tools/experience_regression.py`，只运行新增或尚未通过的用例。

自动读取入口、课程时区修复和工作台精简的本轮说明与验收记录见 [自动加载与课表修复](docs/autoload-time-cleanup-20260922.md)。

本地凭据与 Cookie 的自动恢复、前台重试和退出隔离说明见 [参考项目登录恢复对齐](docs/reference-session-recovery-20260922.md)。

## 并发验收与分阶段测速

`./backend-check.command` 默认使用与 Flutter 相同的有界并发入队与共享 Runtime 模型；`--concurrency 1–8` 调整同时提交的就绪任务数，`--mode serial` 选择单任务比较基线。认证和可变 Runtime 仍互斥执行，不会并发重登或绕过校园请求门禁。

每轮 `report.json`、`report.md` 和 `timings.csv` 记录依赖/调度/Runtime 排队、执行、人工输入、HTTP 响应头与正文、解析、缓存和认证续接阶段；JSON 包含微秒级统计和 P50/P95/P99。后端 App 日志同样记录阶段耗时与操作汇总，不只终端显示时间。

离线回归入口：`./backend-check.command --perf-tests`；`--perf-tests --plan` 或 `--perf-tests --status` 不构建、不登录。默认跳过已通过用例。完整用法、测量边界和并发语义见 [并发验收与测速说明](docs/backend-concurrency-timing-20260922.md)。

run-040846 慢加载修复：默认取消固定 2/3 秒等待，普通 HTTP 有界派发、认证独占，缓存首屏先于在线恢复。证据与验证见 [243 秒慢加载根因修复](docs/latency-repair-run040846-20260922.md)。

run-044238 请求完整性复查：修复取消后不再加载、摘要不更新、目录刷新丢失、过期页面排队读取及前台刷新遗漏，并补齐概览输入证据验证。审计范围、剩余串行边界和验证结果见 [请求完整性审计](docs/request-audit-run044238-20260922.md)。

run-051242 INFO 详情修复：支持参考制度文件 hash 路由、保留重定向导航状态、隔离服务 CSRF，并统一详情与缓存的条目标识。范围、边界和最小复验见 [新闻详情重定向修复](docs/info-detail-redirect-repair-run051242-20260922.md)。
