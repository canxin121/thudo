# 水木里 · Shuimuli 项目改名

本次统一产品、源码、构建与仓库命名。中文显示名为「水木里」，英文为 `Shuimuli`，产品文案为「你的校园日常」。

| 对象 | 当前名称 |
| --- | --- |
| GitHub 仓库 | `canxin121/shuimuli` |
| 本地目录 | `/Volumes/Rc20/Projects/shuimuli` |
| Dart 包名、桌面可执行文件 | `shuimuli` |
| Android namespace/applicationId | `com.shuimuli.shuimuli` |
| Apple bundle ID、Linux application ID | `com.shuimuli.shuimuli` |
| App 类型与设计系统前缀 | `Shuimuli` |
| App 原生桥接库 | `libshuimuli_campus_runtime.dylib` |
| 本地 App 包装检查参数 | `SHUIMULI_MACOS_APP_BUNDLE` |

Flutter/Rust 生成绑定使用固定版本 `flutter_rust_bridge_codegen 2.13.0` 重新生成，不手工替换生成文件。TsinghuaKit 仍是独立 SDK；只同步 App 桥接产物名、默认应用数据目录、日志名和诊断选项，保留统一 transport、账号绑定与错误语义。

## 本地数据与兼容边界

新的应用标识使用新的系统沙箱与 `Shuimuli` 应用数据目录。系统可能要求重新登录或重新选择宿舍位置；改名脚本不读取、复制或迁移密码、Cookie、ticket、CSRF 或账号数据。旧版本地数据保留原位置，未保存的内存会话不会因改名而持久化。

诊断选项使用 `SHUIMULI_REQUEST_INTERVAL_MS`、`SHUIMULI_SESSION_DIR`、`SHUIMULI_LOG_DIR` 和 `SHUIMULI_LOG`。TsinghuaKit 同时接受旧的 `THYOU_` 前缀作为兼容别名，新前缀优先。启动器不隐式设置请求间隔；429/503、Retry-After、有界读取与认证独占语义保持一致。

旧名称只在过期桥接库清理名单与 SDK 兼容标识中保留。已有测试台账、原始运行日志和 Git 历史不重写；文档中的项目名称与路径统一到当前名称，历史测试结果仍只证明当时的源码，不代表本次源码或线上验证。

## 验证范围

改名验证使用静态分析、本机构建和离线 Flutter 生命周期入口。只运行新增或失败项，不默认执行完整 Flutter 套件。Rust 后端回归与真实只读验收继续归 TsinghuaKit，按其 `docs/backend-check.md` 执行；本次不读取真实凭证，不登录校园服务。

已完成的检查：

| 检查 | 结果 |
| --- | --- |
| `flutter analyze --no-pub` | 通过，无问题 |
| `flutter_rust_bridge_codegen generate` | 2.13.0 生成成功，Dart/Rust hash 一致 |
| `flutter build macos --debug --no-pub` | 通过，产物为 `shuimuli.app` |
| `flutter build apk --debug --no-pub --target-platform android-arm64` | 使用 JDK 17 构建通过，产物为 `build/app/outputs/flutter-apk/app-debug.apk` |
| APK 包内元数据 | `aapt2 dump badging` 确认显示名「水木里」、包名 `com.shuimuli.shuimuli`、入口 `com.shuimuli.shuimuli.MainActivity`；ZIP 条目无旧项目名 |
| macOS 产物元数据、原生符号和来源摘要 | 中文显示名、bundle ID、可执行文件均一致；22 个新前缀符号全部可解析，来源摘要匹配当前 SDK 源码 |
| Android/iOS/macOS/Linux/Windows 命名配置 | 包标识、入口目录、显示名与可执行文件配置一致；Apple plist/PBX 语法检查通过 |
| Flutter 生命周期新增/失败项 | 执行 14 项，13 项通过、1 项失败；另外 9 项历史通过记录未重跑 |
| TsinghuaKit 新增存储路径兼容用例 | 通过；验证新前缀优先、旧前缀兼容及拒绝相对路径，仅执行这一新增用例 |
| Git diff 空白检查 | 通过 |

生命周期失败项为 `lifecycle repair: business expiry must synchronize global authentication`，期望 `expired`，实际为 `signedOut`。使用改名前的原始提交 `b112dada3a87623da428cb140863379435ffcaf4`，在隔离工作树中仅执行同一失败项，也复现相同断言失败。没有修改认证行为或该断言；这属于既有问题，不能宣称本轮全部生命周期用例通过。

SDK 的 `session_persistence.rs` 另有三处既有断言的 rustfmt 排版差异；改名前源码快照也能复现，未将无关排版改动混入本次改名。iOS、Linux 和 Windows 本次只验证命名配置，不声称完成平台构建或真实账号验收。

TsinghuaKit 在改名前已有大量未提交改动。本次需要的 App 桥接、数据目录、兼容别名和文案同步保留在该独立仓库的工作区，不将其既有业务改动混入 Shuimuli 的提交。后端回归 runner 同时将新旧会话目录变量指向隔离 fixture，防止新前缀覆盖测试隔离边界。
