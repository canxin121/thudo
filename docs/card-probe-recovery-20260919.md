# 校园卡会话探测拒绝后的首次认证恢复

项目：`/Volumes/Rc20/Projects/thyou`。

## 用户这一次实际运行的结果

对应目录：`.local/backend-check/run-20260918T150531Z-08e03e3d803c461a80269b7e7e15fc0d/`。

统一认证与门户均通过。日志记录统一认证 11 次请求、门户 13 次请求、校园卡仅 1 次请求，总计 25 次。校园卡唯一请求是只读的会话探测 POST，HTTP 200，随后返回固定原因 `campus_card_probe_outer_failure`。该轮没有进入校园卡目标 Identity 登录，没有请求校园卡验证码，也没有执行账户余额或交易读取。

门户阶段记录了 `probe_existing → target_auth_required → mfa_required`，说明本次先检查了可复用会话，然后才收到目标二次认证挑战。门户与校园卡失败不是同一个问题。

原始响应正文没有保存，无法从现有日志得出学校返回的具体错误文案。因此本轮不把 `outer_failure` 改称“密码错误”或“Cookie 肯定过期”，也不根据响应长度猜测正文。原 `report.json`、`report.md` 和 JSONL 文件均保留原样，并核对 SHA-256。

## 缺失的恢复分支

上轮复用优化只允许 `campus_card_cookie_rejected` 进入校园卡目标认证。如果会话探测以 HTTP 200 和合法 JSON 的负面成功标志返回，解析器会给出 `campus_card_probe_outer_failure`，runtime 直接停止。这使“探测未通过，但还没有尝试过校园卡目标登录”的情况无法继续。

本地参考 `thu_reference/thu-info-app/packages/thu-info-lib/src/lib/card.ts` 的 `assureLoginValid` 会先探测已有会话；探测抛错后执行 `cardLogin`，后者完成 `roam("card", ...)` 后再次调用 `getUserInfoFromToken`。即：

```text
已有会话探测 → 必要时首次校园卡 SSO → 回调后重新读取并核对校园卡账号
```

本轮离线执行了该参考文件的实际 `fetchWithParse`、`assureLoginValid`、`cardLogin` 函数体，网络函数替换为固定合成数据，分别验证“回调后通过”和“回调后继续失败”两种结果。Oracle 只证明参考控制流，不冒充原真实响应或学校现网登录结果。

## 本次实现

`ensure_card_session` 仍然先复用已证明的服务能力，再调用现有 Cookie 的账号探测。只有以下两类原因、并且用户已在本轮交互提供主认证密码，才允许一次校园卡目标认证：

- 明确的会话拒绝：`campus_card_cookie_rejected`。
- 该会话探测端点返回的合法负面 envelope：`campus_card_probe_outer_failure`。

第二类仅表示探测被拒绝，并不单独证明认证失效；它允许的是首次目标 SSO，不是直接标记服务可用。现有 Identity Cookie 和服务器给出的免密码续接会优先使用。服务器直接返回目标 handoff 时不提交密码、不发验证码；服务器确实要求密码或二次认证时才进入对应步骤。

网络失败、HTTP 503/429、错误来源、HTML 维护页、无效 JSON、畸形 envelope、错误账号、未知加密失败，仍然停止，不复制参考库对所有异常都重新登录的宽泛 catch 行为。账户/交易等业务读接口的 `card_read_rejected` 不进入本次恢复分支。

## 防止循环和虚假成功

在第一次校园卡目标 Identity 请求发出之前，runtime 设置私有的 `card_auth_attempted` 标志。标志在失败、取消或后续业务证明未通过时保留，不因为另一个功能再次调用 establish 而清除。只有显式新登录/退出重建会话时才重置。

正在等待验证码时沿用现有挑战，不建立第二条认证链。回调后必须重新调用校园卡会话探测，并核对 `loginuser` 与当前已认证的 Identity 账号一致。HTTP 200、Cookie 更新、成功页面、验证码通过都不能单独替代此项业务证明。

回调后仍拒绝或账号不匹配时，原始失败原因继续进入报告；后续重复 establish 返回 `campus_card_auth_attempt_exhausted`，不重放 ticket、不再次提交密码、不再发验证码。不影响已通过的 Identity 和 INFO 服务。

卡目标来源现在统一取已存在的 Rust 适配器配置，正常部署仍为原来的固定校园卡来源，未新增面向 Flutter/终端的 URL 覆盖参数。配置注入仅用于本地回归。`finish_card_handoff` 也在 GET 前检查来源和 userinfo/fragment，错误来源不会先请求再判断。

## 日志改进

新增固定事件 `card_session_probe`，区分：

```text
card_probe_before_handoff   目标认证之前的会话探测
card_probe_after_handoff    目标认证回调之后的账号证明
```

同时记录固定结果与原因代码。复用日志新增 `probe_denied_initial_handoff` 和 `initial_handoff_exhausted`，便于确认是否进入了一次目标认证，或者因已尝试而停止。

不记录响应文本、用户名、卡号、密码、验证码、ticket、CSRF 或 Cookie。没有修改日志级别来泄漏原始数据，也没有重写旧报告。

## 本地验证

13 项新增校园卡回归全部通过，包含首次负面探测、已有 SSO 不要求验证码、学校挑战后的用户验证、SM2 密码只提交一次、回调后二次探测、账号不匹配、网络失败不重试、业务读取不触发认证、缺少本轮密码不自动登录、错误来源不访问、退出复位，以及日志不泄漏合成秘密。

原有 384 条 passed 台账逐项保持不变，未重跑；累计 397 passed 不是现网通过数量。首批测试中的 INFO fixture 一度缺少适配器/入口证明，补齐后验证服务隔离；没有把该 fixture 前置条件错误计作真实产品故障。

终端已通过实际 `backend-check.command --plan --case campus_card_session` 重建，只列出统一认证与校园卡会话两项。全部 Rust 目标及 `terminal-check` feature 的类型检查通过，保留既有未使用代码警告。

生产代码变更限定为 `rust/src/api/runtime.rs` 和日志词表 `rust/src/telemetry_labels.rs`，另新增 `runtime_card_probe_tests.rs`。校园卡底层金额/正文解析、门户导航、可信设备策略、终端设备持久化、Flutter/Dart、生成桥接和 Cargo 依赖均未修改。

审计目录：`.local/card-probe-recovery-20260919/`。其中保存修改前源码、原报告与参考源码摘要、参考 oracle、精确补丁、测试过程与构建核验结果。原生 App 构建/安装最终状态以 `native-build-result.json`、`native-integration.json` 和 `verification-summary.json` 为准。

实际原生构建已完成并安装，状态为 `installed_and_verified`：3,713 个既有非 Rust 导出保留，Rust/Dart 的 FRB 哈希 `-189388060` 一致，完整 App 的 deep/strict 签名检查通过。Flutter kernel、Dart 动态库和 Flutter 引擎摘要均保持不变，旧 framework 和签名资源有回滚备份。没有启动 App 或发起实际账号请求。

补充的五场景参考 oracle 核对了健康账号、负面探测、畸形 JSON、网络异常和不同账号。参考 catch 会对后四者都执行目标登录；本修复有意只恢复明确会话拒绝/合法负面探测，保留其余情况的停止边界，不照搬过宽的异常重登录。

## 下一轮只测校园卡会话

```bash
cd /Volumes/Rc20/Projects/thyou && ./backend-check.command --case campus_card_session --log trace
```

此计划不执行门户测试，避免为这次校园卡排查重复走已通过的门户认证。它仍是新进程，统一认证需要用户输入；校园卡是否另需验证码由学校实际返回的目标挑战决定，不能保证只有一次。

本轮没有重新登录真实账号、发送真实验证码、登记可信设备或调用校园接口。当前确认的是缺失恢复分支已修正并通过本地完整链路验证，最终线上结果仍以用户的新报告为准。
