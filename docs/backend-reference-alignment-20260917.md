# 后端参考实现对齐与认证修复（2026-09-17）

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

## 范围与结论

工作项目：`/Volumes/Rc20/Projects/shuimuli`。参考目录：`/Volumes/Rc20/Projects/thu_reference`。

本轮围绕已有账号登录后仍无法继续门户、校园卡认证的问题，修复 Rust 中的服务二次认证路由、挑战生命周期、TOTP/短信字段和校园卡凭证表单，并收紧 HTTP 响应诊断的脱敏边界。不是把参考 App 的重试、密码保存、并行请求或页面逻辑整体移植到本项目。

19 项本轮专项回归分批通过，其中 14 项在生产修复前实际失败、修复后通过；其余 5 项是成功路径和安全边界验证。原先 128 项 passed 台账条目逐项保持不变且没有重跑；准备阶段另有 3 项此前已存在但未入账的测试首次执行通过。因此累计台账为 150 passed、0 failed，不表示本次执行了全量 150 项测试，也不表示全部线上功能已恢复。

生产逻辑改动集中于 `rust/src/api/runtime.rs`、`rust/src/identity_session.rs`、`rust/src/transport.rs`。`rust/src/lib.rs` 仅注册测试模块；新增 `rust/src/reference_test_support.rs` 仅提供本地 HTTP fixture。Flutter/Dart 源码、Dart 测试、生成桥接代码和 Cargo 依赖未修改。

## 固定参考版本

| 参考实现 | 固定提交 | 本轮使用的证据 |
|---|---|---|
| `thu-info-community/thu-info-app` | `1dd651b331d2401caa016e141ad12d00ca5375e6` | `packages/thu-info-lib/src/lib/core.ts` 的 `twoFactorAuth` 和 `roam`；用户选择方法后执行对应验证码动作，服务漫游采用五字段表单 |
| `Harry-Chen/thu-learn-lib` | `2c72b4e8da6fd7eb14549bf7bf186fe2f0c3143a` | `src/index.ts` 的 `login` 和 `src/urls.ts`；`checkSingle` 与凭证提交分支不同，但提交结果都可能要求二次认证 |
| `lyrenius/thu-learn-cli` | `69b95cb7afa41199654923600b545b95f1429b3f` | `src/client.rs`；共享 Cookie 与 CSRF 的服务读取边界，作为成功路径对照，不采用其磁盘凭证导入方式 |

完整参考版本核对见 `.local/reference-alignment-20260917/source-verification.json`。本轮只使用已克隆的固定版本，不通过仓库页面的 `updated_at` 推断协议变化。

当前 THU Info 的库位于 monorepo 内，许可证为 BSL；不是旧独立 MIT 库。此次使用其协议行为作对照，Rust 修复和 fixture 独立编写，未复制其实现代码或品牌素材。

## 修复内容

### 1. 服务挑战接入现有登录界面，而不是假装整体已经完成

原来的 `status()` 只看 Identity registry。Identity 已认证但 Portal/Card 等待验证码时，公开 DTO 仍是 `authenticated`，且不返回服务挑战的方法列表；正常 `send_second_factor_code` 和 `complete_second_factor` 也只调用主身份认证流程。

现在对于有效的、与仍然有效的 Identity runtime 关联的服务挑战，公开状态返回 `requires_second_factor`，附带服务端实际声明的方法及脱敏手机号。主身份认证与已经证明的 Learn 等内部会话不被清除。等待服务验证码时，公开 `overview_available=false`，以满足已有 Dart 状态契约；这不是伪造或销毁内部服务证明。

现有 Flutter bridge 方法无需重新生成：公开发送/提交接口优先处理真正待完成的认证阶段；服务验证码提交保留调用方选择的 `mobile`、`sms`、`wechat` 或 `totp`。原 backend-only runner 的单参数 `complete_service_second_factor` 保留企业微信兼容入口，正常 UI 不再被它固定为企业微信。

无有效 Identity 证明、挑战已过期或方法不可用时，服务二次认证不会发起请求。

### 2. 修正服务验证码的 wire action 与短信别名

服务 TOTP 原来错误地使用 `VERITY_CODE`。现在按参考行为使用 `VERITY_TOTP_CODE`，短信和企业微信仍使用服务规定的 `VERITY_CODE` 拼写。

`sms` 与 `mobile` 可作为历史调用别名，但发送到服务器的是该挑战实际声明的值。不能因为 UI 传入 `sms` 就向只声明 `mobile` 的服务器原样提交；反方向也作相同处理。未知方法不回退为企业微信或其他默认值。

### 3. 保留免密码提交后出现的服务挑战

原来 Portal/Card 在成功提交 `checkSingle` 后，若页面要求二次认证，会直接返回“免密码续接未确认”，没有发现并保留可继续的挑战。

现在可信表单的实际提交结果与凭证提交结果使用同一服务挑战注册逻辑：读取一次 `FIND_APPROACHES`、保存目标服务和可用方式，然后暂停当前服务建立。不会把初始 GET 页面里的通用二次认证模板文字当作一次已经完成的凭证提交，也不会在 trusted POST 之后再自动补发密码。

Fixture 验证了这条路径恰好包含一次表单 GET、一次 trusted POST 和一次方式查询，没有验证码自动发送、密码 POST 或额外服务请求。

### 4. 隔离挑战，避免后续认证覆盖它

在服务挑战尚未完成时，不允许 Portal/Card 再打开另一条 Identity 登录链，或因多个功能重试而重新打开同一登录页。这既避免验证码用途被替换，也避免后续请求覆盖共享 Identity Cookie 中的认证上下文。

独立服务的已有证明不因此被销毁。用户显式重新登录仍会走原来的 session reset，清除旧挑战并开始新的认证上下文。

### 5. 未知验证结果不允许重放；明确拒绝允许人工纠正

在方法和挑战的本地校验通过后，提交验证码前即取走当前待验证挑战。只有服务器明确返回验证码拒绝时，才保留它供用户输入另一个验证码。

网络结果不明、503、异常 JSON、未确认成功或后续重定向失败，不会把原挑战重新暴露为可重复提交的验证码请求。没有自动重发、自动重新登录或“失败再发一次”。失败也不会清空已经证明的主身份会话。

即使验证码 JSON 已通过，仍须经过原有成功 flow、来源/路径白名单和目标服务证明。未知来源的 `redirectUrl` 在发起 GET 前被拒绝；普通 200 或成功文字不能直接获得校园卡/INFO 业务能力。

### 6. 调试验证暂停与人工继续分开

原来的 `live_validation_finished` 同时挡住自动业务请求和用户继续待完成的服务验证码操作。

现在仅允许当前有效服务挑战的显式验证码操作越过自动读取暂停；不会清除暂停标志，不会开启另一个自动验证批次，也不会重复历史 passed 项。普通概览和业务自动读取继续被阻止。完成服务 handoff 后仍需其真实业务证明，随后才按已有 runtime 规则保存恢复状态。

### 7. 校园卡凭证表单对齐服务漫游契约

校园卡原来额外携带主登录用的 `deviceName`、`fingerGenPrint3`、`singleLogin`。现在与参考服务漫游一致，仅发送 `i_user`、`i_pass`、`fingerPrint`、`fingerGenPrint`、`i_captcha`。

`i_pass` 继续由 Rust 使用当前页面 SM2 公钥加密并携带 `04` 前缀。该修改证明请求字段一致，不据此断言额外字段就是此前真实校园卡失败的唯一原因。

### 8. HTTP 响应 Debug 不输出带凭据的完整 URL

`CampusTextResponse` 原本虽隐藏正文，却直接输出 `final_url`。认证信息可能位于 userinfo、path、query 或 fragment，仅删除 query 也不充分。

现在只记录 origin、HTTP 状态、正文长度和是否存在未跟随跳转。新增 fixture 覆盖密码、路径 ticket、查询 ticket/CSRF、fragment 和正文均不出现在 Debug 字符串中。

## 验证内容

19 项专项回归覆盖：公开 DTO 与现有接口路由、TOTP 和短信选择、挑战和 Identity 过期、未授权方法零请求拒绝、Portal/Card 挑战隔离、两个 trusted 提交分支、调试暂停、结果不明的验证码请求不重放、人工纠错、校园卡字段、诊断脱敏，以及带 Cookie 更新的成功回调和未知来源拒绝。

其中成功回调 fixture 验证：验证码只提交一次；验证响应更新的 Cookie 进入下一次 callback GET；验证码不跟随 GET；目标 ticket 仍作为内部证据交给服务层，没有直接宣称目标业务 session 成功。

测试全部使用 `127.0.0.1` 临时端口和合成账号/验证码，经过现有 `CampusHttpTransport`。当时精确选择新增/失败项执行；没有运行整个 Flutter/Rust 测试套件，也没有覆盖写入旧 passed 结果。当前 Rust 回归工具与操作说明归 TsinghuaKit 管理，见 [后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

机器记录：

```text
.local/reference-alignment-20260917/source-verification.json
.local/reference-alignment-20260917/source-changes.patch
.local/reference-alignment-20260917/baseline-regressions.log
.local/reference-alignment-20260917/fix-2fa-regressions.log
.local/reference-alignment-20260917/baseline-challenge-lifecycle.log
.local/reference-alignment-20260917/fix-challenge-lifecycle.log
.local/reference-alignment-20260917/baseline-wire-success-diagnostics.log
.local/reference-alignment-20260917/fix-wire-diagnostics.log
.local/backend-regression/results.json
```

修改前源码和摘要保存在同目录 `before/`、`before-sha256.json`；原生框架、签名资源和主执行文件另存于 `native-before/`。这些备份不含真实账号凭证。

## 原生构建与线上验收

本机当前 Xcode 拒绝 macOS 10.15 部署目标，日志要求至少 12.0。本轮使用命令行 `MACOSX_DEPLOYMENT_TARGET=12.0` 成功构建当前 Mac 的 Debug Rust framework，不修改项目部署目标或系统组件，不宣称这个构建仍兼容 macOS 10.15。构建期间也出现了本机 CoreDevice/CoreSimulator 版本不匹配警告；没有修改全局工具链来规避这些警告。

首次默认目标构建失败；第二次构建的外层调用超时，但 Rust 子进程继续完成了静态库编译。确认这些子进程退出后，才再次执行 Xcode 完成 framework 链接，最终 `native-build-final-result.json` 的退出码为 0，没有启动重叠构建。

新框架已替换到现有调试包：

```text
/Volumes/Rc20/Projects/shuimuli/build/macos/Build/Products/Debug/shuimuli.app
```

| 原生验收 | 结果 |
|---|---|
| CPU 架构 | arm64 |
| 原有非 Rust 导出符号 | 3,713 / 3,713 全部保留 |
| 框架加载检查 | 成功；只调用无账号/网络副作用的 FRB 内容哈希函数 |
| Rust/Dart 桥接内容哈希 | 均为 `-189388060` |
| `shuimuli.debug.dylib`、`App.framework/App`、`FlutterMacOS.framework/FlutterMacOS` | SHA-256 与替换前完全一致 |
| 新框架与整体 App 签名 | ad-hoc 签名；`codesign --verify --deep --strict` 通过 |
| App 启动和校园请求 | 未执行 |

最终可核对记录：`.local/reference-alignment-20260917/native-integration.json`。原框架和签名均有备份，替换流程设有失败回滚；实际结果为 `installed_and_verified`。本次只加载 framework 验证桥接，不初始化校园 runtime，不将它计为真实账号测试。

本轮没有读取或导出真实密码、Cookie、ticket、CSRF、验证码，没有启动 App 或发起校园业务请求。离线回归、ABI/签名检查和真实账号验证是不同证据。本轮尚未验证当前真实账号的完整 ID → WebVPN → Learn/教务/INFO/校园卡链路，也未证明所有参考仓库中的其他业务 API 已完全对齐。线上验收须在更新后的同一 Rust runtime 内，完成用户交互登录，再按未通过项进行只读、串行、限流验证。
