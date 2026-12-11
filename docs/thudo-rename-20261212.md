# THUdo 项目改名说明

本次将产品、源码、平台配置、构建产物与文档统一更名为 `THUdo`（产品文案保持「你的校园日常」）。历史改名记录保留在 [水木里改名说明](shuimuli-rename-20261018.md)。

| 对象 | 当前名称 |
| --- | --- |
| 显示名与品牌名 | `THUdo` |
| 单字徽标（`AppBrand.monogram`） | `T` |
| GitHub 仓库 | `canxin121/thudo` |
| 本地目录 | `/Volumes/Rc20/Projects/thudo` |
| Dart 包名、桌面可执行文件 | `thudo` |
| Android namespace / applicationId | `com.thudo.thudo` |
| Apple bundle ID、Linux application ID | `com.thudo.thudo` |
| App 类型与设计系统前缀 | `Thudo` |
| App 原生桥接库 | `libthudo_campus_runtime.dylib` |
| 本地 App 包装检查参数 | `THUDO_MACOS_APP_BUNDLE` |

## 本地数据与兼容边界

新的应用标识使用新的系统沙箱与 `THUdo` 应用数据目录（macOS 容器 `com.thudo.thudo`、`Application Support/THUdo`、`Logs/THUdo` 等）。旧版目录数据保留原位置，改名过程不读取、复制或迁移密码、Cookie、ticket、CSRF 或账号数据。

诊断与路径环境变量优先读取新前缀，并保留旧前缀作为向后兼容回退：

- `THUDO_REQUEST_INTERVAL_MS` → `SHUIMULI_REQUEST_INTERVAL_MS` → `THYOU_REQUEST_INTERVAL_MS`
- `THUDO_SESSION_DIR` → `SHUIMULI_SESSION_DIR` → `THYOU_SESSION_DIR`
- `THUDO_LOG_DIR` → `SHUIMULI_LOG_DIR` → `THYOU_LOG_DIR`
- `THUDO_LOG` → `SHUIMULI_LOG` → `THYOU_LOG`

macOS 桥接构建脚本 `tools/build_macos_campus_runtime.py` 将 `libshuimuli_legacy_runtime.dylib`、`libshuimuli_campus_runtime.dylib` 与 `libthudo_legacy_runtime.dylib` 加入过期产物清理列表，防止增量构建残留旧动态库。

## 验证范围与结果

改名验证使用 FRB 重新生成、静态分析、本机离线构建、定向单元测试与离线 Flutter 生命周期入口，不默认执行完整 Flutter 测试套件，不读取真实凭证，不登录校园服务。

已完成的检查：

| 检查 | 结果 |
| --- | --- |
| `flutter_rust_bridge_codegen generate`（2.13.0） | 通过；重新生成 `lib/src/rust/frb_generated*.dart`（`stem: 'thudo_campus_runtime'`）与 `../TsinghuaKit/rust/crates/tsinghua-kit-app-bridge/src/frb_generated.rs`，Dart/Rust 内容哈希一致（`-91525207`），`frbgen_thudo_` 符号 22 个、`frbgen_shuimuli_` 符号 0 个 |
| `flutter pub get` 与 `flutter analyze` | 通过，0 issues |
| `dart analyze --suppress-analytics` 与 `tool/tsinghua_kit_consumer_smoke.dart` | 通过，0 issues |
| Apple `.plist` / `.pbxproj` 语法（`plutil -lint`） | 4 个文件全部通过 |
| Android/macOS/IDE XML 语法校验 | 6 个文件全部通过 |
| `tools/` 与 `TsinghuaKit/tools/backend_live.py` 语法及 `tools/test_flutter_lifecycle_check.py` | 8 项单元测试全部通过 |
| `rustfmt --edition 2024 --check`（本轮修改的 Rust 引擎文件） | 本轮改动行全部符合格式 |
| 双仓库残留扫描 | `thudo` 仅剩历史文档与 `tools/build_macos_campus_runtime.py` 过期动态库清理名单；`TsinghuaKit` 仅剩兼容环境变量回退及单测用例 |
| `flutter build macos --debug --no-pub` | 通过（本机 `rustc 1.97.0` / Xcode 27 环境下配合 `CARGO_PROFILE_RELEASE_STRIP=none` 规避 release strip 对 proc-macro dylib 的影响）；产物 `build/macos/Build/Products/Debug/thudo.app` |
| macOS 产物元数据、原生符号、来源摘要与桥接冒烟测试 | `Info.plist` 显示名 `THUdo`、bundle ID `com.thudo.thudo`、可执行文件 `thudo`；`libthudo_campus_runtime.dylib` 含 22 个 `frbgen_thudo_` 符号（0 个旧前缀）；`Contents/Resources/campus-runtime-build.json` 哈希 `-91525207` 与 `TsinghuaKit` 源码一致；`test/native/macos_bridge_smoke_test.dart`（`--dart-define=THUDO_MACOS_APP_BUNDLE=...` + `FRB_DART_LOAD_EXTERNAL_LIBRARY_NATIVE_LIB_DIR`）通过 |
| `flutter build apk --debug --no-pub --target-platform android-arm64`（JDK 17） | 通过；产物 `build/app/outputs/flutter-apk/app-debug.apk`；`aapt2 dump badging` 确认显示名 `THUdo`、包名 `com.thudo.thudo`、入口 `com.thudo.thudo.MainActivity`，ZIP 条目无 `shuimuli` 残留 |
| 定向 Flutter 单测（`campus_auth_controller_test`、`campus_native_bridge_test`、`residence_preferences_test`） | 19 项通过、1 项失败（既有问题，见下文） |
| `python3 tools/flutter_lifecycle_check.py` | 复现既有失败 1 项（`newly passed=0, failed=1; campus requests=0`；`--status`：`total=23`，`passed_historical_source=22`，`failed=1`） |
| TsinghuaKit 定向 Rust 检查 | `cargo test --locked -p tsinghua_kit_engine --lib storage_override_tests` 通过（1 passed, 0 failed）；`cargo check --locked -p tsinghua_kit_app_bridge --lib` 通过 |
| `git diff --check` | 通过，无空白问题 |

既有失败项说明（均未篡改断言或掩盖失败）：

- 生命周期失败项：`lifecycle repair: business expiry must synchronize global authentication`，复现 [水木里改名说明](shuimuli-rename-20261018.md) 中已记录的改名前既有失败。
- `test/data/residence_preferences_test.dart` 中 `residence preferences are saved privately and isolated by account` 期望 `building-17`，实际返回 `ncrkiz1`；`lib/data/residence_preferences.dart` 本轮未修改，测试文件仅替换包名与临时目录前缀，属改名前既有失败。

iOS、Linux 与 Windows 本次仅验证命名配置，不声称完成对应平台构建或真实账号线上验收。`TsinghuaKit` 在本次改名前工作区已存在大量未提交业务改动，改名所需的桥接、目录兼容与文案更新保留在其独立仓库工作区，未混入 `thudo` 提交。
