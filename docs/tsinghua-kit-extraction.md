# TsinghuaKit 与 Shuimuli 当前集成方式

## 源码与会话

Rust 协议实现、SDK 和 backend check 位于同级独立仓库 `../TsinghuaKit`。Shuimuli 的 `pubspec.yaml` 当前使用 `path: ../TsinghuaKit`，不再解析到旧 Git revision 的 pub cache。必须将两个仓库放在同一个父目录下。

此前，SDK 依赖固定在 `d8db976`，校园页面的旧桥更停留在 `46b4461`。因此本地 backend check 的后端修复无法进入 App；只重新构建旧桥不能修复这个差异。

现在 `rust/crates/tsinghua-kit-app-bridge/Cargo.toml` 的 `[lib].path` 直接指向 `../tsinghua-kit-engine/src/lib.rs`。App 桥与 backend check 编译相同的 engine 源文件，包括当前工作区的未提交修改。App 桥的独立 feature 只增加对应的 FFI 表，不复制另一份协议实现。

生产校园页面仍使用 `campusRuntimeProvider` / `FrbCampusRuntimeGateway` 的一个 Runtime。新 SDK 的账号无关洗衣功能使用 `Client`。账号相关页面逐步迁移至 SDK facade 的工作仍未完成，不允许在迁移期间另建 Runtime 重复登录校园账号。

## 两套 FFI 表

- SDK `Client` 桥：SDK 自己的生成配置与 `lib/src/rust`，由 SDK 的 Cargokit plugin 构建。
- App `CampusRuntime` 桥：Shuimuli 的 `flutter_rust_bridge.yaml`，Dart 输出 `lib/src/rust`；Rust 输出在 SDK 的 `tsinghua-kit-app-bridge/src/frb_generated.rs`。

两者的原生符号表和内容 hash 不同。macOS 上，`lib/data/campus_native_bridge.dart` 从当前 App bundle 显式加载 `Contents/Frameworks/libshuimuli_campus_runtime.dylib`，不能误加载 SDK framework。库路径不依赖启动工作目录。

## 生成与打包

生成器和 runtime 均使用 `flutter_rust_bridge` 2.13.0。生成文件不能手改。

```sh
# 在 Shuimuli 根目录：生成 App 页面桥接
flutter pub get
flutter_rust_bridge_codegen generate
flutter build macos --debug --no-pub

# SDK Client 契约变更时，在 TsinghuaKit 根目录生成 SDK 桥
flutter_rust_bridge_codegen generate
```

macOS `Bundle Campus Runtime` build phase 执行 `tools/build_macos_campus_runtime.py`：

1. 验证 Dart package 确实解析到同级 SDK 工作区。
2. 验证 App bridge 直接编译当前 engine 源文件。
3. 验证生成的 Dart/Rust 内容 hash 一致。
4. 编译目标架构、打包独立 dylib、设置 install name、签名并读取实际导出 hash。
5. 移除增量构建中的废弃 legacy dylib。
6. 写入 `Contents/Resources/campus-runtime-build.json`，记录 SDK HEAD、包含未提交修改的 engine/bridge 源码 SHA-256 与内容 hash。

原 `.local/tsinghua-kit-source` 和 `.local/tsinghua-kit-accounts-runtime` 不再作为构建源。旧 legacy lock/patch 方案已经移除。本轮打包修复只在 macOS 实现；其他平台不能据此宣称已经通过新桥验证。

## 启动与账号管理

App 先渲染界面，再连接校园组件。连接失败在登录页内提供显式重试，账号无关入口保持可用。

设置展示 Rust 返回的校园与网络自助账号状态，支持分别退出、重新登录。网络退出清除其证明、验证码上下文和设备目标，校园会话保持可用。校园退出关闭共享 Identity/WebVPN 通道，网络账号只保留选择并标记失效；之后校园重新登录不会自动恢复网络账号证明。

升级兼容允许仅残留的旧加密密钥文件与当前格式共存：不读取、不删除该密钥，也不把它视为会话证明。旧会话快照、符号链接或不安全权限仍明确报错，账号恢复仍走当前认证流程。

账号状态从现有 SDK `auth_status()` 投影，不添加第二套认证判断。账号隔离用独立临时目录的 Rust fixture 验证，不创建真实会话。

## 目录与校园卡接口对齐

当前 SDK 的 TUNet 刷新和断开能力使用 `local_network_context`，其含义是本机网络上下文。App 的目录校验与展示已同步该类型，只允许它用于对应能力；不能拿它替代校园或网络自助账号的认证。旧 App 曾因此拒绝整个服务目录。

校园卡先复用当前 Identity Cookie 做一次目标站点续接。目标站点实际返回密码表单后，Rust 才建立绑定当前账号、目标来源和短时有效期的一次性验证上下文。App 的校园卡页面按需显示密码输入，不保存本次输入；多个页面共用一次验证，取消或失败后不自动重提。需要二次认证时继续走同一 Runtime 的认证页面，不重登整个校园账号。

## 验证范围

App 原生打包检查只验证 FFI 初始化和无状态调用，不是线上业务验证。App 集成读取必须复用运行中 App 的同一个 Runtime；backend check 的通过记录也不能作为 App 页面已通过的证据。

Rust 后端验收遵循 TsinghuaKit 的 `docs/backend-check.md`。Shuimuli 不保留第二份后端 checker。历史文档中旧源码路径和版本代表当时的记录。

## 2026-10-03 App 修复验证记录

已在本机 macOS Debug bundle 验证，使用运行中 App 的同一个 `FrbCampusRuntimeGateway` 和 Rust Runtime，未启动第二个账号 checker。

- 网络学堂课程、成绩、INFO 新闻、考试查询、一站式待办、图书馆区域目录、教室楼宇列表：App gateway 返回 `live / ready`。考试和待办为空时保留后端明确的空结果。
- 学期课表、概览：返回有效的 `cache / ready`；概览无分区错误，未把缓存标记为实时。
- 校园卡：修复前报告 `campus_card_probe_outer_failure`；修复后在 App 页面中经过一次目标站点续接，`card_probe_after_handoff` 为 `verified`，账户读取成功。随后页面缓存读取为 `cache / ready`。没有重复提交主账号登录。
- 服务目录：修复前只有 `tunet` 的 `local_network_context` 条目被 App decoder 拒绝，导致全目录报错；修复后实际 Runtime 返回的 10 个条目均通过 App decoder，并在服务页显示。该检查不执行网络自助或门户登录操作。
- 实际运行的深色账号设置、校园卡和服务目录已查看；页面工具栏合并标题、来源和刷新，根服务页去掉额外返回按钮。
- 定向离线验证通过：账号隔离与恢复证明、旧密钥残留兼容及旧快照拒绝、校园卡 Cookie 续接与密码交互、目录新权限类型与账号权限拒绝、根目录导航、原生双桥与实际 Rust 目录契约。修改涉及的 Dart 静态分析已清理。
- macOS 构建成功，App 签名通过 `codesign --verify --deep --strict`；打包脚本核对生成桥与实际 dylib hash。完整源码来源见 bundle 的 `campus-runtime-build.json`。

这份记录属于 App 集成修复。此前隐藏的七项后端能力（培养完成、体检、评教、教参检索、研讨室目录、研讨室记录、图书馆预约）本轮未重新做后端线上验收，仍保留原有未验收状态。网络自助业务接口按用户要求未做线上验证；独立账号管理使用离线 fixture 验证。
