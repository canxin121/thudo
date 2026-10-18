# 登录默认保持会话，不再提供自动续接开关

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

## 产品行为

正常 App 登录默认启用 Rust 管理的凭证保存与会话恢复，不再让用户在登录页选择“允许自动续接”。`LoginPage` 删除复选框、私有凭证库实现说明、历史初始值以及提交回调中的开关参数。正常登录和启动状态失败后的登录入口都显式传入 `rememberCredentials: true`。

旧会话返回 `automaticRecoveryEnabled: false` 不会再决定下一次手动登录的行为。该状态仍忠实表示后端当前有没有恢复资格，不伪造为开启。没有保存凭据的旧会话需要用户下次正常登录后才能建立恢复能力；本次不扫描、读取或补造用户凭据。

## 安全与实现边界

- `信任此设备` 仍是独立安全选择，不因为默认保持会话就自动登记设备或发送验证码。
- 凭证、Cookie、恢复租约和身份校验仍属于 Rust。Flutter 不持久化密码，也不绕过请求限速或重放结果不明确的认证。
- 显式退出登录仍撤销恢复资格、结束内存会话并清理本地凭证。没有“退出后再自动登回来”的行为。
- Rust 的低层 `remember_credentials` 参数保留给已有内部调用、临时运行时和离线验证，不改变这些接口的安全契约；App 登录页面不再暴露它。
- 凭证未保留的提示调整为“自动续接凭证未保留，请重新登录”，不再引导用户寻找已经移除的开关。Dart 同时兼容旧版 native 返回的旧文案，错误本身仍然明确显示。

## 回归范围

新增 `test/experience/login_defaults_test.dart`，验证开关确实移除、两个 App 登录入口均传递默认恢复授权、旧会话标志不影响重新登录、退出后不自动重登，以及没有改变设备信任和验证码行为。

旧 `test/login_page_test.dart` 的两项开关专属测试由上述新契约替代；其他学段推断测试只适配提交回调参数，不重复执行已经通过的历史用例。

Rust 增加两项离线 fixture 测试，检查凭证缺失保留真实失败提示，以及退出后恢复标志和缓存账号上下文失效。测试只访问隔离的合成运行时，不读取真实凭据或请求校园接口。

Flutter 生命周期回归仍由 Shuimuli 的专用工具管理；Rust 后端回归入口已迁至 TsinghuaKit，当前说明见 [后端验收指南](../../TsinghuaKit/docs/backend-check.md)。历史台账只跳过当时已经通过的用例。

## 本轮验证

- 新增 Flutter 回归：6 项通过、0 项失败；此前已通过的 33 项体验用例未重复执行。
- 新增 Rust 离线回归：2 项通过、0 项失败；没有执行完整历史测试套件。
- `dart analyze lib test`：正常退出，无问题。
- 测试过程未读取真实凭据、登录真实账号或发送验证码。

Flutter 台账为 `.local/experience-regression/results.json`；Rust 台账为 `.local/backend-regression/results.json`。上述结果只证明本地新契约与安全边界，不冒充真实账号线上续接验证。

macOS Debug 构建成功：`CARGO_NET_OFFLINE=true COCOAPODS_DISABLE_STATS=true flutter build macos --debug --no-pub`，退出码 0。产物为 `build/macos/Build/Products/Debug/shuimuli.app`。未强制重启当前运行的 App，避免打断用户现有会话。
