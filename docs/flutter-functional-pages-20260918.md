# Flutter 功能页改造与整包交付

项目：`/Volumes/Rc20/Projects/shuimuli`。本次续接此前中断的功能页改造，完成剩余入口、状态边界、测试及完整 macOS App 构建。

## 交付结果

首页服务卡片、服务目录和应用内功能操作均接到实际工作页，不再先进入只有功能说明和使用条件的服务介绍页。覆盖当前 Rust 服务目录对用户可见的 **9 类服务、18 个功能标签**；侧栏/底栏的课程和课表也接入实际页面，通知入口进入 INFO，待办入口进入只读待办列表。

完整 Flutter App 已更新至：

```text
/Volumes/Rc20/Projects/shuimuli/build/macos/Build/Products/Debug/shuimuli.app
```

这次是重新编译和安装 Flutter 界面包，不是仅替换 Rust framework。已核对新 App 的 `kernel_blob.bin` 与旧版不同，且包含新 `ServiceWorkspacePage`、工作页实现、标签导航及日期选择代码。

## 点击后进入的页面

| 入口 | 实际页面与交互 |
|---|---|
| 网络学堂 | 我的课程、课程搜索、点击指定课程查看公告、切换课程读取公告、按日期读取课表 |
| 教务系统 | 成绩查询、按课程名称搜索和学期筛选、完整本科考试安排；不虚构研究生考试接口或未知考试日期筛选 |
| 校园资讯 | INFO 资讯列表、关键词搜索、分页、文章正文与附件信息页面 |
| 图书馆 | 场馆/区域树、服务器返回的区域及开放时段选择、座位查询、独立插座状态查询 |
| 校园卡 | 账户余额及持卡信息、卡状态、限额、有效期、交易明细、日期范围选择及最近 30 天查询；日期窗口最多 31 天 |
| 教室查询 | 楼栋选择、服务器提供的周次、教室状态结果和显式刷新 |
| 宿舍电费 | 当前余额、更新时间、缴费记录 |
| 网络自助 | 独立服务登录、在线设备、设备操作确认、网络账户、套餐/用量/余额 |
| 校园网 | 连接状态、独立登录、断开前确认、状态刷新 |

课程列表搜索、成绩筛选只对本次已取得的显示数据做本地过滤，不因输入每个字符重复请求后端。查询、登录、状态和业务语义仍由 Rust runtime 决定；没有新增 Flutter HTTP、Cookie 或加密实现。

待办页面显示后端概览实际提供的只读待办窗口，不宣称拥有尚未接入的全量历史作业、提交作业或修改完成状态能力。现有公开接口没有提供的预约、充值、挂失、选退课、附件下载等操作，不通过占位按钮或成功提示假装可用。

## 路由和页面结构

`ServiceWorkspacePage` 负责服务标题、状态、功能标签、进入时的目录核验与连接入口。`service_workspace_content.dart` 将每个业务功能接到现有的类型化 gateway；`ServiceFeatureFrame` 让已有经过验证的读取组件可以在完整页面中使用，不再只作为小弹窗出现。

`OverviewPage` 的实际应用回调通过 `open_page` 进入工作页；课程和课表侧栏目标使用新的页面 builder。通用组件中保留的旧 `ServiceDetailPage` 是未配置业务路由时的兼容展示，不是这次交付 App 的服务入口目标。

工作页支持独立返回、页面内滚动、窄屏布局以及加载、明确空结果、错误、待连接和二次认证状态。照片/视觉预览用的合成数据只存在于测试，不存在生产假数据分支。

## 登录和错误状态的交互

打开页面先读取 Rust 服务目录，不因为 UI 有某个标签就假定当前账号具备该能力。只有已确认可用且被明确提供的能力才挂载 reader。

未连接的服务直接在其功能页展示连接操作。点击连接、需要验证码时完成用户交互验证，然后返回同一工作页显示内容；不会绕回服务介绍页，也不会自动发送验证码。独立网络账号仍使用既有 Rust 登录流程。

未配置和当前账号未开放的功能显示准确状态，不诱导用户反复登录；不会把请求失败展示成成功空列表。读失败停留在可见错误状态，只有用户显式重试/刷新才发起新请求。断网和设备操作沿用原有确认步骤。

### 本次续接补齐的四个问题

1. **默认进入可用功能。** 当服务默认标签没有被当前账户提供、但另一个标签可以使用时，普通服务入口现在选择第一个实际可用的功能。用户明确指定的未开放功能不会被偷偷换成别的页面。
2. **状态不确定时不保留可操作的旧 reader。** 静默目录更新失败后，工作页暂停并显示明确错误，不继续沿用过期能力，也不自动重发业务请求。
3. **退出登录关闭旧业务路由。** 仅重建 `MaterialApp.home` 会让旧的 pushed 工作页挡在登录页上面；现在真实会话结束后会清理这些路由。
4. **切换账号不保留上一账号的页面内容。** 页面栈和主壳按账户边界清理，不请求上一账号的新数据。相同账号的状态刷新仍保留当前页面，避免无意义重载。

同时验证了选择另一区域、重新获取时段后查询使用当前服务器返回的 ID；取消验证码页面不会自动重发、重连或读取业务数据。

## 验收结果

| 项目 | 结果 |
|---|---|
| 功能页测试 | 38 项通过 |
| 前次已完成测试 | 24 条 passed 记录逐项保留，本次没有重跑 |
| 续接新增测试 | 14 项；四个问题先失败后修复，其余为正常路径和边界控制 |
| `dart analyze lib test` | No issues found |
| Rust 源码和生成桥接 | 相对最近后端验收摘要完全未变 |
| 后端回归台账 | 原有 269 条保持不变，没有重跑或以此宣称新线上验证 |
| 完整 macOS Runner 构建 | 成功 |
| 新 Dart kernel | 与旧版不同，并确认包含功能页代码 |
| 原有非 Rust 导出 | 3,713 / 3,713 保留 |
| Rust/Dart FRB 内容哈希 | `-189388060`，一致 |
| App 签名与权限 | ad-hoc，deep + strict 校验通过，原有 DebugProfile entitlements 一致 |

页面测试使用明确的 test fixture gateway，未连接校园账号。覆盖九类默认入口、二级能力页面、连接与验证码、列表筛选、实际日期选择、服务权限、延迟响应、错误不自动重试、退出/切换账号及取消验证等场景。

桌面和手机尺寸测试已生成以下预览：

```text
.local/flutter-functional-pages-20260918/previews/courses-desktop-final.png
.local/flutter-functional-pages-20260918/previews/card-compact-phone-final.png
.local/flutter-functional-pages-20260918/previews/library-phone-final.png
```

尺寸分别为 1280×900、320×640、390×844。中文字体仅由测试在本机加载，用于避免测试默认方块字影响预览；未复制字体文件进产品或交付目录。预览是合成数据渲染，不是用户真实账户截图。

## 整包构建和安装边界

先用 `flutter build macos --debug --no-pub --config-only` 准备工程，再以完整 Runner workspace 构建到独立 staging products 目录。首次外层构建调用超时；确认本项目的 Flutter 子进程退出后才继续构建，没有重叠启动本项目编译，也没有停止其他项目的编译进程。最终完整构建退出码为 0。

当前机器 Xcode 要求使用 `MACOSX_DEPLOYMENT_TARGET=12.0` 的命令行覆盖。该覆盖只用于本机调试构建，Runner 项目文件保持原摘要，不把此次 arm64 调试包称为已验证兼容 macOS 10.15。现有 CoreDevice/CoreSimulator 版本警告没有被隐藏，也没有为构建修改全局 Xcode 或系统组件。

签名和原生桥接校验先在 staging 中完成，安装使用旧 App 改名备份、新 App 移入的回滚流程。首次权限元数据校验遇到本机 `codesign --entitlements -` 返回人类可读文本而非 XML，流程已自动回滚；改用明确 XML 输出验证原权限一致后，再完成安装。该中间失败不是忽略签名错误：所有签名命令本身均成功，最终仍重新检查了完整签名和 kernel 摘要。

旧版完整 App 保存在：

```text
/Volumes/Rc20/Projects/shuimuli/.local/flutter-functional-pages-20260918/continuation/replaced-shuimuli.app
```

前次开始工作时的完整备份也保留在 `app-before/shuimuli.app`。本次没有清理用户应用容器、账号或持久化数据。

## 源码与记录

主要实现：

```text
lib/features/services/service_workspace_page.dart
lib/features/services/service_workspace_content.dart
lib/features/services/widgets/service_feature_frame.dart
lib/app.dart
lib/features/overview/overview_page.dart
lib/features/shell/app_shell.dart
```

新增本地化使用 Flutter SDK 自带的 `flutter_localizations`；没有增加新的外部 HTTP 或凭证存储依赖。测试 runner 是 `tools/frontend_functional_regression.py`，只运行 `test/functional_pages/` 中尚未通过的测试，不默认执行旧测试套件。

机器记录位于 `.local/flutter-functional-pages-20260918/`：`results.json` 是逐例记录，`source-verification.json` 和 `source-changes.patch` 是源码与改造范围，`continuation/` 保存续接备份、Dart 分析、完整构建和安装结果。原始 pubspec 两个文件在前次快照中只有修改前摘要而没有文本副本，补丁明确不假装包含其原始全文；续接开始时的 pubspec 文本另有完整备份。

最终汇总为 `verification-summary.json`，整包安装记录为 `continuation/app-integration.json`。

## 未执行的验证

已确认的是：功能入口真正接入业务页面、页面测试与 Dart 检查通过、新 Flutter kernel 已编译并安装、桥接及签名正常。

未执行真实登录、发送真实验证码、读取校园数据、支付、预约或真实设备断开；也没有自动启动 App，以避免恢复已有会话后触发未请求的校园验证。页面能正确呈现 loading/error/empty/ready 不等于校园服务当前都在线可用。

用户打开新版后，页面通过同一 Rust runtime 的现有账号绑定、能力和来源验证读取真实数据。未接入的后端能力仍如实显示边界，不通过介绍页、演示数据或虚假成功按钮掩盖。
