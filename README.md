# THUdo

THUdo 是面向清华校园生活的跨平台工作台。Flutter 负责界面与交互，Rust 负责协议请求、数据清洗、聚合和本地业务规则；两层之间通过 `flutter_rust_bridge` 的生成绑定连接。

应用显示名与品牌名为 `THUdo`，Dart 包与项目目录为 `thudo`，各平台应用标识统一为 `com.thudo.thudo`。仓库地址为 [canxin121/thudo](https://github.com/canxin121/thudo)。命名、旧版数据边界和验证记录见 [项目改名说明](docs/thudo-rename-20261212.md)。

当前仓库包含第一条可运行的概览垂直切片：统一认证登录、可继续的二次认证、响应式概览页、课程/待办/校园服务卡片、加载与空状态，以及由 Rust runtime 持有的 live 数据源边界。真实校园服务的协议细节不会泄漏到 Flutter 页面。

## 目录

```text
lib/
  core/                 自制设计系统、主题令牌和响应式组件
  features/             按业务能力组织的 Flutter 页面
  state/                Riverpod 异步状态与 repository 注入边界
  data/                 Flutter 视图模型 repository 和 Rust runtime wrapper
  src/rust/             flutter_rust_bridge 生成的 Dart 绑定
tools/                  App 构建与 Flutter 契约检查
docs/                   协议和架构记录
```

`TsinghuaKit` 不放在本仓库内部，而是作为同级目录 `../TsinghuaKit` 的独立 public Git checkout 存在；App 当前通过 path 依赖使用同级工作区。

Rust crate 与 Flutter FFI 构建插件已拆分到 public 仓库 [TsinghuaKit](https://github.com/canxin121/TsinghuaKit)。App 通过 `pubspec.yaml` 的 `path: ../TsinghuaKit` 使用本地 SDK；业务协议实现不再复制在本仓库。

## 本地开发

环境要求：Flutter 3.44.4 及以上、Dart 3.12.2 及以上、Rust stable 1.85 及以上。项目目标平台为 Android、iOS、macOS、Windows 和 Linux。

```bash
flutter pub get
cargo fmt --manifest-path ../TsinghuaKit/rust/Cargo.toml --all -- --check
flutter run -d macos
```

`../TsinghuaKit` 是 THUdo 同级目录下的独立 Git checkout，不在本仓库内部。App 的 SDK 依赖和校园桥接现在都使用这个工作区，包含工作区中尚未提交的后端修复。校园页面仍通过 `CampusRuntimeGateway` 使用一个校园 Runtime；无需校园账号的洗衣页面使用 SDK 的 `Client`。校园桥接 crate `tsinghua-kit-app-bridge` 直接编译 `tsinghua-kit-engine/src/lib.rs`，与 backend check 使用同一份后端源文件。详情见 [桥接与构建说明](docs/tsinghua-kit-extraction.md)。

修改对外 FFI 契约后，使用 2.13.0 生成器在对应目录重新生成，不手改生成文件：

```bash
# THUdo 的 CampusRuntime 页面桥接，在 THUdo 根目录执行
flutter_rust_bridge_codegen generate
# SDK 的 Client 桥接，在 SDK 根目录执行
cd ../TsinghuaKit
flutter_rust_bridge_codegen generate
```

macOS 构建自动运行 `tools/build_macos_campus_runtime.py`，校验本地 SDK 路径及 Dart/Rust 桥接摘要，编译当前 engine 并打包独立的 `libthudo_campus_runtime.dylib`。构建来源（Git revision、包含未提交修改的源码 SHA-256、桥接 hash）写入 App 内 `Contents/Resources/campus-runtime-build.json`，防止新 Dart 页面误加载旧本地库。旧 `.local` checkout 和兼容补丁不再参与构建。

App 先显示界面，再连接校园组件；连接失败在登录表单内提供重试，洗衣入口仍可使用。登录默认由 Rust 在本机保存凭据，页面不提供保存开关。一次主动登录会在同一个 Runtime 中顺序连接校园卡、校园服务通道、信息门户、网络学堂、教务、图书馆、教室查询和电费，然后准备网络自助验证码；需要二次认证时就地继续，完成后只推进未执行的步骤。网络自助优先使用已保存的独立账号；没有独立账号时使用本次校园账号，页面直接显示验证码，允许稍后完成。启动恢复不重复这次主动登录流程。

设置中的校园账号与网络自助账号分别显示 Rust 本地会话状态，可分别退出、重新登录。网络自助依赖校园账号的 WebVPN 通道：退出校园账号后保留网络账号选择并标记失效，只有网络自助本身通过账号证明后才显示已登录。

本轮同源校园桥接打包针对 macOS；其他平台的桥接打包尚需接入并重新验证。历史 Android 根工程使用 Flutter 3.44.4 对应的 AGP 9.0.1、Gradle 9.1.0 和 Kotlin 2.3.20；Rust plugin module 已对齐到 AGP 9.0.1 和 Java 17。Android debug APK 已在 NDK `28.2.13676358` 和四个 Android Rust target（armv7、arm64、x86_64、i686）上验证。构建时请让 Gradle 使用 JDK 17 或其他受当前 Gradle 支持的版本；本机的 Java 26 会导致 Gradle 报 `Unsupported class file major version 70`。

```bash
JAVA_HOME=/path/to/jdk-17 flutter build apk --debug
```

Rust 层可以独立验证：

```bash
cargo fmt --manifest-path ../TsinghuaKit/rust/Cargo.toml --all -- --check
cargo test --manifest-path ../TsinghuaKit/rust/Cargo.toml --locked --all-targets
cargo clippy --manifest-path ../TsinghuaKit/rust/Cargo.toml --locked --all-targets --all-features -- -D warnings
```

ForUI 采用与当前 Flutter stable/Dart SDK 兼容的最新稳定版 `0.25.0`。ForUI `0.26.0` 当前要求 Dart `>=3.13.0-0`，升级 Flutter SDK 后再执行 `flutter pub upgrade --major-versions`。`flutter_rust_bridge`、Rust bridge CLI 和 Rust runtime 固定在稳定版 `2.13.0`，生成器与 runtime 必须保持同版本。TsinghuaKit FFI plugin 使用当前 SDK 可解析的 `ffigen 21.0.0`；`ffigen 22.0.0` 依赖的 code assets 链与 Flutter 3.44.4 的 SDK pinned `meta` 不兼容。

依赖审计显示 `intl 0.20.3` 虽然兼容当前 Dart SDK，但 Flutter 3.44.4 自带的 `flutter_localizations` 固定 `intl 0.20.2`，因此当前锁文件无法解析到 0.20.3。`flutter_riverpod 3.4.3`、`go_router 18.0.1`、`flutter_lints 6.0.0` 和 Rust 侧直接依赖已是当前 registry 可用的稳定版本；ForUI 0.26.0 和 flutter_rust_bridge 2.14 beta 要等 Flutter/Dart 或 bridge 稳定版升级后再评估。

概览页当前由 Rust-owned `CampusRuntime` 持有 Cookie、identity session、Learn/Registrar handoff 和 live resolver；Flutter 只通过 `CampusRuntimeGateway` 取得稳定状态 DTO 与 source-aware 概览 DTO。日期、时间和标识符在 bridge 中使用字符串表示，Flutter 页面不解析 HTML、Cookie、ticket、CSRF 或完整请求 URL。登录页会在 Rust 内部读取登录页公钥并完成 SM2 PKE wire password 转换，primary 登录需要二次认证时会保留同一个 Cookie session，Flutter 只负责选择验证方式、发送验证码和提交验证码。

facade 同时返回 `source`、`status` 和可选的 `sectionErrors`：`live`、`cache`、`demo` 用于来源追踪，`ready`、`stale`、`error` 用于判断是否可展示。Flutter repository 会保留 live/cache/demo、ready/stale 和分区错误语义，在 error、缺少数据或日期不一致时抛出数据源错误，不会静默填入演示数据。旧的 `load_overview` bridge endpoint 仍保留为显式 demo fixture，应用启动路径不再调用它。网络学堂作业列表由 Rust-owned `LearnTodoSource` 读取，并将待完成、已提交和已批改作业映射为带截止时间的待办；课程或待办请求失败时，其他分区仍可展示，失败分区显示可重试状态。概览缓存文件在 Rust 中按账号派生隔离 key，文件名不包含用户名。

概览异步生命周期由 `OverviewController` 管理，repository 通过 Riverpod provider 注入。桌面和移动端页面只接收 `OverviewData`，不会直接创建 Rust bridge 或 HTTP client。

首页把课程作业与网上服务大厅事项合并为一张“待办事项”卡片：课程作业使用作业图标并显示课程名称和北京时间截止日期，服务大厅事项使用各自状态图标，“全部”可查看完整清单。课表不再重复显示“本周作业截止”，作业统一在待办中查看。两个数据源各自保留加载、错误和来源状态，任一方不可用都不会被当作已验证的空结果。完整列表、缓存版本与验证范围见 [课程作业截止日期](docs/homework-deadlines-20261018.md)。

Rust 请求层目前已经具备通用 GET query、POST form、POST JSON、Cookie jar 和严格 JSONP 解码。统一认证 bootstrap 会沿 WebVPN → OAuth → 动态 identity 登录页链路建立 Cookie session，并只读取一次带签名上下文的登录页；它把页面提供的 SM2 公钥直接交给 `IdentitySessionOrchestrator`，避免重复消费动态登录 URL。编排器把明文密码转换成 `04` 开头的未压缩 C1、C1C3C2 wire value，并且只有在 allowlist handoff 被页面、重定向、隐藏表单、受控脚本或 meta refresh 证实后才推进 Identity session；ticketless handoff 必须在同一 Cookie session 中实际 GET，不能从成功文案或普通 HTTP 200 伪造 ticket。`IdentityExecutionClient` 只接受短生命周期 wire password，避免把密码学和 transport 混在一起。二次认证支持 `FIND_APPROACHES`、`SEND_CODE`、`VERITY_CODE`、`VERITY_TOTP_CODE`，验证成功后还会跟随服务端 redirect 页面并再次检查 handoff；配置可选信任设备时，saveFinger 仍在同一个 Rust-owned Cookie session 中执行并只返回脱敏状态。

网络学堂 client 负责 roaming、角色路由、CSRF、课程 JSON 和 HTTP 200 失效页分类，`LearnSessionOrchestrator` 会在 identity ticket roaming 后只凭可靠 CSRF 证据推进网络学堂 session；`LearnTodoSource` 复用同一个 Cookie transport 和绑定的 Learn CSRF，按课程读取三个学生作业列表并解析截止时间；教务 client 负责 ALL_ZHJW ticket 交换、严格的裸文本/双引号 ticket 解析、独立登录、28 天课表窗口和 JSONP 映射，`RegistrarSessionOrchestrator` 只有在课表 JSONP 成功解码后才推进 Registrar session；INFO、USEREG 和 TUNet 分别保留自己的字段、路径、响应和摘要 profile。当前公开 Portal.js 的 token-keyed HMAC-MD5/srun_bx1 profile 已在 Rust 中实现；旧客户端的其他摘要约定保持显式不支持，不自动回退。INFO/USEREG execution client 已通过共享 transport 执行请求。`CampusLiveDataSource` 会把网络学堂课程 JSON、作业待办和教务 JSONP 课表聚合成 `CampusDataSource`，`CampusOverviewResolver` 已实现 live-first、日期校验、无错误完整响应的原子缓存写入以及 fresh/stale cache fallback。`SessionRegistry` 为每个 `ServiceId` 保存独立的认证状态，`SessionCoordinator` 提供统一的状态转换和 deadline 扫描；ticket/CSRF 绑定服务且快照只记录是否存在凭据，它们不持久化密码、cookie、ticket 或 CSRF。`CampusRuntime` 在完成 identity → Learn → Registrar 的 proof 后才创建 live resolver，并向 Flutter 隐藏底层错误细节。

## 设计约束

- 页面只依赖领域模型和 repository，不直接发 HTTP 请求或解析校园网站响应。
- 每个校园服务使用独立 adapter，先记录入口、认证流程、请求参数、响应样例和来源，再进入领域模型。
- 参考实现用于协议和交互研究。MPL-2.0/MIT/BSL/GPL 项目的代码和品牌素材按各自许可证处理；没有明确许可证的仓库只做行为参考，不复制代码。
- UI 文案保持短而可扫读；解释、协议差异和开发说明放在 `docs/`，不塞进产品页面。
- 生成的 bridge 文件标记为生成物，Rust 手写逻辑维护在 [TsinghuaKit](https://github.com/canxin121/TsinghuaKit) 的 `rust/crates/tsinghua-kit-engine/src/api/`，Flutter 高层交互放在本仓库的 repository 层。


## Rust 后端验收

Rust 后端 checker、回归测试和真实只读验收统一由 [TsinghuaKit 管理](https://github.com/canxin121/TsinghuaKit/blob/main/docs/backend-check.md)。本仓库不再保留后端验收启动器、Rust 后端回归入口或真实账号验收说明；后端修复与验证请以 TsinghuaKit 的指南为准。

## Flutter 本地凭证生命周期回归

该回归仅运行 THUdo 的 Flutter 生命周期契约，不调用校园接口、不读取真实应用凭证，也不执行 Rust 测试。

```bash
# 只查看计划
python3 tools/flutter_lifecycle_check.py --plan

# 仅执行新增或失败的 Flutter 契约
python3 tools/flutter_lifecycle_check.py

# 查看当前源码与历史通过证据
python3 tools/flutter_lifecycle_check.py --status

# 明确要求重验源码已变化的本地用例
python3 tools/flutter_lifecycle_check.py --current
```

实现边界、测试矩阵与 Flutter 复验记录见 `docs/credential-lifecycle-repair-20260921.md`。


## 即用体验与首页定制

THUdo 首页默认展示网络学堂、教务、宿舍电费、校园卡、资讯和图书馆，已支持的摘要会自动显示在入口卡片中。首页与服务目录共用目录状态，卡片可直接进入对应功能；自动更新、预加载、模块排序和紧凑布局可在设置中调整。

“宿舍与洗衣位置”支持保存宿舍楼、楼层和房间。洗衣楼栋从服务商目录选择，设备页还能记住具体洗衣房；首页空闲设备数与设备页使用同一个默认位置。校园卡流水提供余额走势图，电费历史提供成功缴费金额走势图。尚未通过验收的七项能力暂时隐藏。

架构、数据边界和本轮界面验证记录见 [体验优化说明](docs/experience-optimization-20260921.md)。

新增体验回归：`python3 tools/experience_regression.py`，只运行新增或尚未通过的用例。

自动读取入口、课程时区修复和工作台精简的本轮说明与验收记录见 [自动加载与课表修复](docs/autoload-time-cleanup-20260922.md)。

课表按窗口高度等比适配、日期表头改为单行的说明见 [课表铺满窗口与单行日期表头](docs/schedule-board-fitting-20261019.md)。

本地凭据与 Cookie 的自动恢复、前台重试和退出隔离说明见 [参考项目登录恢复对齐](docs/reference-session-recovery-20260922.md)。

后端并发验收与测速由 TsinghuaKit 维护，详见其[并发验收与测速说明](https://github.com/canxin121/TsinghuaKit/blob/main/docs/backend-concurrency-timing-20260922.md)。

run-040846 慢加载修复：默认取消固定 2/3 秒等待，普通 HTTP 有界派发、认证独占，缓存首屏先于在线恢复。证据与验证见 [243 秒慢加载根因修复](docs/latency-repair-run040846-20260922.md)。

run-044238 请求完整性复查：修复取消后不再加载、摘要不更新、目录刷新丢失、过期页面排队读取及前台刷新遗漏，并补齐概览输入证据验证。审计范围、剩余串行边界和验证结果见 [请求完整性审计](docs/request-audit-run044238-20260922.md)。

run-051242 INFO 详情修复：支持参考制度文件 hash 路由、保留重定向导航状态、隔离服务 CSRF，并统一详情与缓存的条目标识。范围、边界和最小复验见 [新闻详情重定向修复](docs/info-detail-redirect-repair-run051242-20260922.md)。
