# 统一认证通过后的门户、校园卡与网络状态修复

项目：`/Volumes/Rc20/Projects/thyou`。

## 真实运行的证据与限制

对应用户运行：`.local/backend-check/run-20260918T065723Z-1cd6c7e352ed4928932c93cf3c5d2a5a/`。

| 项目 | 实际结果 |
|---|---|
| 统一认证 | 通过，用户完成二次认证，8 次 HTTP 请求 |
| WebVPN 门户 | 11 次请求后失败，验证码后的导航回到 Identity 登录页 |
| 校园卡会话 | 通过，用户完成二次认证，8 次请求 |
| 校园卡账户 | 1 次 POST，HTTP 200，解析未通过 |
| 校园卡交易 | 1 次 POST，HTTP 200，解析未通过 |
| TUNet | 1 次 GET，JSONP 正面响应；整体在线但请求地址未获得在线/离线证明 |

该轮总计 30 次请求。其他门户依赖业务被阻塞，没有逐个访问后失败。原始报告和 JSONL 日志完整保留，并对内容作 SHA-256 核验，没有把旧失败改为通过。

旧日志没有保存完整 HTML/JSON，也没有足够的校园卡字段错误细节。因此不能从它反推出这一次实际回调 URL 的全部 query 或校园卡金额原始格式。下面修复的是代码中已经用独立合成 fixture 实际复现、足以造成此类结果的缺陷；这不等于已经重新完成真实账号的线上验收。

## 1. OAuth callback 的 ticket 不能误当成 Learn 服务票据

原代码将所有带 `ticket` 的 cookie-handoff URL 排除。若 Identity 成功页提供的是 `OAuth /thu-oauth/... ?ticket=...`，这个地址会从页面证据中消失；随后 `redirect2Jsp` 可能在验证码成功证明下被当作已结束的无票据回调，而 OAuth/WebVPN Cookie 交换根本没有发生。

现在严格区分两类用途：

- 学堂/教务等服务票据仍由已有服务票据边界管理，不当成普通跳转。
- 显式配置的 OAuth origin、显式 `/thu-oauth/` 路由下，一个非空且格式有效的 `ticket` 可以作为待消费导航，保留原始 URL，通过同一 Cookie transport 请求；它在 `AnchorTicket` 的服务票据字段仍为 `None`，不会被绑定成 Learn/Registrar 凭证。

该规则不开放任意来源或任意 broker 路径。错误 origin、`/lb-auth/` 携带 ticket、重复/编码重复 query、空值、控制字符、非法转义、用户信息和 fragment 均继续拒绝。Identity 的 `checkSingle` 参数限制和二次认证 JSON 的直接重定向限制没有放宽。

测试证明：验证码验证 POST → Identity 回调 → OAuth GET → WebVPN GET/Set-Cookie 均各执行一次。OAuth 故障不再被静默跳过；消耗后的验证码不能重新提交；验证码和 broker token 不被转发为后续业务凭证。INFO 等目标服务仍须独立证明 CSRF 和账号绑定，完成导航不直接授予其业务权限。

涉及 `identity_client.rs` 的 `navigation_query_allowed`、HTML/script/meta 续接解析和正常 handoff 路径。

## 2. 校园卡整数“分”的 JSON 小数写法无损兼容

原解析仅接受 serde_json 的整数 variant，所以 JSON 数值 `12300.00`、`-1250.0` 虽然数学上是整数分，也被拒绝。直接明文成功和 AES 解密后的成功返回都经过该限制。

现在在 `balance`、`txamt`、`maxconstolamt`、`maxconsamt` 这些明确的金额字段上，从原始 JSON token 做十进制字符运算，然后产生精确的 i64。没有先转换为 f64，没有四舍五入，也没有把元误乘或误除为分。其他服务 JSON 不受影响。

处理的例子：

| 原始 JSON 数值 | 结果 |
|---|---|
| `12300.00` | 精确为 12300 分 |
| `-1.25e3` | 精确为 -1250 分 |
| `9007199254740993.0` | 保留每一分，不丢精度 |
| i64 最大/最小整数的小数写法 | 在范围内精确保留 |
| `1.0000000000000000000001` | 拒绝分以下金额，不允许舍入到 1 |
| 超出 i64 范围、非数值、布尔值 | 拒绝 |
| 字符串 `"123.0"` | 仍拒绝，不进行新的隐式字符串转换 |

只启用已有 `serde_json` 版本的 `raw_value` feature，Cargo.lock 和依赖版本未改变。直接返回及加密返回在进入通用 `Value`/重编码前都走相同的精确解析。现有金额符号、日期窗口、页完整性、交易 ID 和账号绑定限制保持。

本轮没有因为正文未知而把姓名、部门、日期、商户等缺失/错误字段随意设成空值。如果还有其他字段兼容问题，应以新增的具体错误代码继续定位，而不是显示虚假余额或空交易。

## 3. 响应失败不再只剩笼统分类

校园卡适配器提供固定的 `card_read_*` 原因，区分 JSON、envelope、字段缺失、文本类型、金额、整数、日期、日期范围、加密格式、来源/路径、账号不一致等。

日志事件 `card_read_failure` 记录固定操作、固定原因和固定 `data_field` 类别；不包含卡号、金额、姓名、日期值、原始字段内容或响应正文。公共错误含同一固定代码，终端报告不会再把它全部压成 `campus_card_response`。

`portal_navigation_failure` 保留已有的精确终止阶段，例如 `portal_identity_entry_password_form`，而不是全部压成 `portal_session_unconfirmed`。日志词表补齐了代码中既有固定原因；之前部分明确原因被日志白名单丢弃的问题也已修正。任意动态字符串仍不允许通过。

## 4. 校园网地址不匹配不是“已经证明本机在线”

本轮实际日志显示 positive JSONP 和整体在线，但请求地址绑定后为 unknown。新增分类在响应确实提供同地址族的不同非空在线 IP 时给出 `tunet_address_mismatch`；其他未知/矛盾状态继续为 `tunet_state_unproven`。

终端解释代理、VPN、NAT 或其他设备会话可能导致这种差异，但不会声称已经查明是哪一种。不会改用响应里的地址假装证明本机，不自动登录/断开校园网，不输出具体 IP 或用户名。

## 本地验证

本轮新增 15 项回归全部通过，其中 6 项先在旧实现上失败后修复。原有 305 条 passed 条目逐项保持不变，未重新执行；累计台账为 320 passed。累计数字不能当成本轮全套历史测试或现网通过数。

覆盖 broker 链路、故障不静默略过、URL/query 边界、script/meta 导航、明文/加密精确金额、fraction/溢出拒绝、账号不一致、运行时会话隔离、固定诊断字段和敏感值不入日志。

有一次新增加密 fixture 的补丁插入位置错误，编译器检查后已移回测试模块，未修改原有 SSO profile。该编译失败没有执行测试或计为产品缺陷；过程日志保留。

`cargo check --offline --locked --all-targets --features terminal-check` 通过，仍有既有未使用代码警告。终端实际二进制已构建，并核对与当前源码摘要一致。

## 交付和审计

工作目录 `.local/service-handoff-repair-20260918/` 保存修改前源码、原真实日志/报告摘要、本轮补丁、新用例历史、终端构建和原生构建/安装证据。最终 App 集成状态以 `native-integration.json` 和 `verification-summary.json` 为准。

实际安装状态为 `installed_and_verified`。修复后的 framework 已接入 `build/macos/Build/Products/Debug/thyou.app`；3,713 个既有非 Rust 导出保留，Rust/Dart 桥接哈希 `-189388060` 一致，完整 App 的 deep/strict 签名校验通过。原 Flutter kernel、Dart 动态库和 Flutter 引擎摘要均保持不变，旧 framework 和签名资源有回滚备份。

初次原生构建的外层调用超时；确认子编译进程自然退出、静态库已完成后，才继续 framework 链接，没有启动重叠编译。最终原生构建退出码 0；初次超时记录和本机既有模拟器组件警告均保留。

仅更新 Rust 后端，Flutter/Dart 和生成桥接不修改。原生构建沿用本机命令行 macOS 12.0 override，不修改全局 Xcode 或工程最低版本。现有 CoreSimulator 警告不作为校园业务失败依据；构建期间不启动 App，不产生新的真实认证或服务请求。

## 下一轮用户手动验收

```bash
cd /Volumes/Rc20/Projects/thyou && ./backend-check.command --case portal_bootstrap --case campus_card_account --case campus_card_transactions --log trace
```

计划仅包含统一认证、门户、校园卡会话、账户、交易五项，不重跑其他下游接口或 TUNet。新进程的必要认证不能用已经退出进程的旧内存会话替代，所以仍由用户完成登录及服务明确要求的验证码。

本轮没有替用户重新登录，密码/验证码只在用户自己的终端输入。修复后究竟哪几个真实业务恢复，以这一次新的实际报告为准。
