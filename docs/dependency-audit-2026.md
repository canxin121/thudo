# Shuimuli 依赖审计（2026-09-11）

本次依赖审计主体调整了依赖清单、依赖锁文件和本报告，没有修改 Flutter 页面或 FRB 生成文件。随后为兑现 crate 已声明的 Rust 1.85 兼容边界，补做了不改变协议行为的条件表达式兼容性清理，并收尾了 identity session 的字段同步。审计目标是尽量使用当前 registry 中的稳定版本，同时保持现有 Flutter 3.44 / Dart 3.12、FRB 2.13 和 Rust 1.85 的兼容边界。

## 审计边界与依据

当前环境如下：

| 项目 | 当前值 |
| --- | --- |
| Flutter | 3.44.4 stable |
| Dart | 3.12.2 |
| Rust 当前工具链 | 1.97.0 |
| Rust 已安装的兼容工具链 | 1.85.0 |
| crate 声明的 `rust-version` | 1.85 |
| FRB Dart package | 2.13.0 |
| FRB Rust crate | `=2.13.0` |

版本信息来自本机 Flutter/Dart/Rust 工具链、pub.dev package metadata、crates.io package metadata、Flutter SDK 自带的 `flutter_localizations/pubspec.yaml`，以及 Cargo 的 Rust 1.85 兼容解析结果。主要核对了：

- `flutter pub get`、`dart pub outdated --json`；
- `cargo update`、`cargo update --locked --dry-run`、`cargo tree`；
- pub.dev 的 package/version metadata，例如 [ForUI 0.25.0](https://pub.dev/api/packages/forui/versions/0.25.0)、[ForUI 0.26.0](https://pub.dev/api/packages/forui/versions/0.26.0) 和 [FRB package metadata](https://pub.dev/api/packages/flutter_rust_bridge)；
- crates.io 的 package/version metadata，例如 [reqwest 0.13.5](https://crates.io/api/v1/crates/reqwest/0.13.5)、[SM2 0.14.0-rc.15](https://crates.io/api/v1/crates/sm2/0.14.0-rc.15)、[HMAC 0.13.0](https://crates.io/api/v1/crates/hmac/0.13.0) 和 [SHA-1 0.11.0](https://crates.io/api/v1/crates/sha1/0.11.0)。

## 已升级

### Rust crate

| 依赖 | 变更 | 原因 |
| --- | --- | --- |
| `sha1` | `0.10.6` 约束 / lock 中的 `0.10.7` → `0.11.0` | 当前稳定版本；registry metadata 声明 MSRV Rust 1.85。现有 `Sha1`/`Digest` 用法没有产生 API 编译错误。 |
| Cargo transitive lock entries | 按 Rust 1.85 兼容解析刷新 | `cpufeatures` 更新到 `0.3.1`，并同步更新了 Cargo 可安全更新的 `autocfg`、`bumpalo`、`cfg-if`、`log`、`memchr`、`pin-project-lite`、`slab`、`unicode-ident` 等锁定包。 |

### Cargokit build tool

`rust_builder/cargokit/build_tool/pubspec.yaml` 中的依赖原先是为了没有独立 runner lock 而固定的旧版本。本次保留“固定版本”的策略，但将固定值更新到当前可用的稳定版本；对应锁文件为 `rust_builder/cargokit/build_tool/pubspec.lock`。

| 依赖 | 变更 |
| --- | --- |
| `logging` | `1.2.0` → `1.3.0` |
| `path` | `1.8.0` → `1.9.1` |
| `version` | `3.0.0` → `3.0.2` |
| `collection` | `1.18.0` → `1.19.1` |
| `ed25519_edwards` | `0.3.1` → `0.3.2` |
| `yaml` | `3.1.2` → `3.1.4` |
| `source_span` | `1.10.0` → `1.10.2` |
| `github` | `9.17.0` → `9.26.0` |
| `args` | `2.4.2` → `2.7.0` |
| `crypto` | `3.0.3` → `3.0.7` |
| `convert` | `3.1.1` → `3.1.2` |
| `http` | `1.1.0` → `1.6.0` |
| `toml` | `0.14.0` → `0.18.0` |
| `lints` | `^2.1.0` → `^6.1.0` |
| `test` | `^1.24.0` → `^1.32.0` |

该 build tool 的 Dart 下限同步从 `>=3.0.0` 调整为 `>=3.11.0`：`test 1.32.0` 要求 Dart 3.11，当前 Flutter 3.44.4 自带 Dart 3.12.2，仍满足约束。`hex 0.2.0` 已经是 registry 中的最新稳定版本，因此没有变化。

## 保留的版本及原因

### Flutter app

| 依赖 | 当前解析版本 | registry 最新信息 | 处理结果 |
| --- | ---: | ---: | --- |
| `flutter_riverpod` | 3.4.3 | 3.4.3 | 已是当前版本；保留。 |
| `flutter_rust_bridge` | 2.13.0 | 稳定版 2.13.0；另有 2.14.0-beta.1 | 保留并继续在 Dart/Rust 两侧精确锁定 2.13.0。beta 版本不进入当前 FRB 生成链。 |
| `forui` | 0.25.0 | 0.26.0 | 保留 `^0.25.0`。0.25.0 要求 Dart `>=3.12.0-0`、Flutter `>=3.44.0-0`；0.26.0 要求 Dart `>=3.13.0-0`、Flutter `>=3.47.0-0`，超出当前 SDK。 |
| `go_router` | 18.0.1 | 18.0.1 | 已是当前版本；保留。 |
| `intl` | 0.20.2 | 0.20.3 | Flutter SDK 的 `flutter_localizations` 将 `intl` 固定为 0.20.2；升级到 0.20.3 会破坏 SDK 的解算，保留。 |
| `flutter_lints` | 6.0.0 | 6.0.0 | 已是当前版本；保留。 |

根应用执行 `flutter pub outdated` 时报告的 9 个可见更新还包括 `clock`、`matcher`、`material_color_utilities`、`meta`、`stack_trace`、`test_api`、`vector_math`。这些包当前都被 Flutter SDK 或已选中的兼容依赖限制，`upgradable` 与 `resolvable` 仍等于当前 lock 版本，因此没有手工覆盖锁文件。

### `rust_builder`

`rust_builder/pubspec.yaml` 和 `rust_builder/pubspec.lock` 保持不变：

- `ffigen 21.0.0` 是当前 Flutter 3.44 SDK 下可解算的版本；
- 尝试升级到最新 `ffigen 22.0.0` 时，`flutter pub get` 明确失败：`ffigen 22 → code_assets 2.0.0 → hooks 2.2.0 → record_use 1.x → meta ^1.19.0`，而 Flutter 3.44 SDK 固定 `meta 1.18.0`；
- `ffi 2.2.0`、`plugin_platform_interface 2.1.8` 和 `flutter_lints 6.0.0` 已是当前可用版本。

### Rust crate

| 依赖 | 当前版本 | 最新信息 | 处理结果 |
| --- | ---: | ---: | --- |
| `async-trait` | 0.1.92 | 0.1.92 | 保留。 |
| `chrono` | 0.4.45 | 0.4.45 | 保留。 |
| `hmac` | 0.12.1 | 稳定版 0.13.0 | 保留 0.12.1。0.13 的 `new_from_slice` 需要引入新的 `KeyInit` trait，而当前业务源码只引入 `Mac`；只升级依赖会引入 API 变化，超出本次依赖审计范围。 |
| `md-5` | 0.10.6 | 稳定版 0.11.0 | 与当前 `hmac 0.12.1` 的 `digest 0.10` API 配套，保留。单独升级会造成 HMAC 类型不兼容。 |
| `reqwest` | 0.13.5 | 0.13.5 | 保留；当前 registry 最新，Rust 1.85 compatible，现有 `rustls`、Cookie、form/query 配置继续有效。 |
| `serde` | 1.0.229 | 1.0.229 | 保留。 |
| `serde_json` | 1.0.151 | 1.0.151 | 保留。 |
| `sm2` | 0.14.0-rc.15 | 最新发布仍为该 RC；最新稳定线为 0.13.3 | 保留当前 RC。现有业务使用 0.14 的 `pke`、预计算表和加密 API；降到稳定 0.13.3 需要业务 API 改动。 |
| `sm3` | 0.5.0 | 0.5.0 | 保留。 |
| `thiserror` | 2.0.20 | 2.0.20 | 保留。 |
| `uuid` | 1.26.1 | 1.26.1 | 保留。 |
| `tokio`（dev） | 1.53.1 | 1.53.1 | 保留。 |

这也解释了为什么没有为了“最新”把 HMAC/MD5 一起切换到 0.13/0.11：那条升级路径需要业务源码至少加入 `KeyInit`，且会切换 digest 主版本，超出本次依赖审计范围。

## SDK 与 MSRV 结论

Cargo 更新使用了 Rust 1.85 兼容解析；本次采用的 `sha1 0.11.0`、`reqwest 0.13.5`、`sm2 0.14.0-rc.15`、`sm3 0.5.0` 等 registry metadata 都没有把依赖解析推到高于 Rust 1.85 的版本。

之前的源码检查还发现 7 处 let-chain 语法在 Rust 1.85 中仍不稳定；这些条件已经改写为等价的嵌套判断，身份 session 的字段和错误类型也已同步。FRB 2.13 生成文件包含一个比 Rust 1.85 更新的 lint 名称，crate 根对此做了兼容性 allow。当前 `cargo +1.85.0 check --manifest-path rust/Cargo.toml --locked --all-targets` 已无警告通过；crate 仍声明 `rust-version = "1.85"`，没有通过提高 MSRV 隐藏兼容性问题。

## 验证记录

通过：

- 根目录 `flutter pub get`；
- `rust_builder/flutter pub get`；
- `rust_builder/cargokit/build_tool/dart pub get`；
- `rust_builder/cargokit/build_tool/dart compile kernel bin/build_tool.dart`；
- `rust_builder/cargokit/build_tool/dart analyze`（只有现有的 dangling library doc comment 信息）；
- `rust_builder/flutter analyze`；
- 根目录 `flutter analyze`；
- 根目录 `flutter test`（20 个测试通过）；
- `cargo fmt --manifest-path rust/Cargo.toml --all -- --check`；
- `cargo +1.85.0 check --manifest-path rust/Cargo.toml --locked --all-targets`；
- `cargo check --manifest-path rust/Cargo.toml --locked --all-targets`；
- `cargo test --manifest-path rust/Cargo.toml --locked --all-targets`（182 个 library tests、1 个 integration test）；
- `cargo clippy --manifest-path rust/Cargo.toml --locked --all-targets --all-features -- -D warnings`；
- `cargo update --manifest-path rust/Cargo.toml --locked --dry-run`，结果为 0 个可在 Rust 1.85 兼容范围内继续更新的包。

当前最终工作区的 `cargo check --manifest-path rust/Cargo.toml --locked --all-targets` 和 Rust 1.85 的对应检查均已通过。这不影响当前依赖锁文件在活跃 Rust 1.97 下的锁定构建结果。

`rust_builder/cargokit/build_tool` 没有 `test/` 目录，因此 `dart test` 没有可执行的测试文件；build tool 的 kernel 编译和静态分析已验证更新后的 API 仍可用。

本报告涉及的可提交依赖文件为：

- `rust/Cargo.toml`、`rust/Cargo.lock`；
- `rust_builder/cargokit/build_tool/pubspec.yaml`、`rust_builder/cargokit/build_tool/pubspec.lock`；
- 根应用和 `rust_builder` 的 pubspec 文件经 `pub get` 验证后保持兼容版本；
- `docs/dependency-audit-2026.md`。
