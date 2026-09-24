# run-055042：WebVPN 与 INFO 续接阶段修复

## 当前结论

本轮修复了一个可复现的 Rust 门户续接缺陷，新增 7 项本地回归全部通过，终端和 macOS Debug App 均已构建。用户确认校外普通网络后，当前终端的真实定向验收已完成：25 项通过、2 项明确跳过、0 项失败/阻塞，退出码 0，门户和 INFO 详情均通过。校园网状态未重新探测，明确不适用，不计为通过。完整结果及覆盖边界见 `docs/backend-check-off-campus-acceptance-20260922.md`。

继续工作前请同时读取本记录和 `.local/portal-boundary-repair-run055042/verification.json`。不要重新执行这 7 项已通过的测试，也不要为复现网络超时反复请求或重新登录。

## 原始报告与复现

原报告：`.local/backend-check/run-20260922T055042Z-de4c6196383f43a091854cc45a643b5c/report.json`。

- 构建指纹：`8d03b7b6410c9cc982f6a2053ef02a449bceca16659c49ba1abbcd6dcd4c286b`。
- 4 项通过、2 项失败、24 项依赖阻塞、4 项跳过，25 次 HTTP 请求。
- 门户失败为 `portal_resume_trusted_unconfirmed`；校园网出口状态失败为 `tunet_status_unconfirmed`，底层记录请求超时。
- 原始文件保持不变，SHA-256 为 `84b65a3e8c03a5a25cf23f8712d508bd98ef736ee064074c6250849de4328c4d`。

脱敏事件显示：WebVPN 登录入口经 OAuth 进入 Identity 表单，执行一次免密码 `checkSingle`，随后经 OAuth 回到 WebVPN 首页；接着进入 INFO 的固定 Identity 应用表单，并在第二次提交前失败。较早 run-051242 中，WebVPN Cookie 已足够完成第一段，只有 INFO 段需要提交，所以同一缺陷没有出现。

对照本地参考项目 `thu_reference/thu-info-app/packages/thu-info-lib/src/lib/core.ts`，WebVPN 包装层登录和 `roam(..., "id", INFO 应用)` 是两个不同的服务步骤。Rust 原来给整个导航链共用一个 `submitted` 布尔量，错误地把第二个应用的首次续接当成第一个应用的重放。

本轮用三个回环服务器复现了上述顺序；新用例在修改生产代码前失败，原因与线上报告同为 `portal_resume_trusted_unconfirmed`。

## Rust 改动

`portal_resume.rs` 只在前一段提交返回明确成功导航或 HTTP 重定向、且实际到达无登录/错误/二次认证标记的 WebVPN 首页后，允许进入 INFO 段。

每段至多提交一次；已经提交的 Identity 应用集合跨阶段保留。`/form/app`、`/form/app/0` 和更换查询参数不能重新取得同一应用的提交资格。应用标识、来源和路径仍严格校验；没有扩大允许的来源或重定向次数。

普通链接、未知提交结果、503、再次返回表单或二次认证均不能释放重放限制。导航完成仍不构成服务证明：必须继续验证 INFO CSRF 和实际账号；缺少 CSRF 或账号不匹配仍失败。所有请求继续经过原 `CampusHttpTransport`，不引入密码回退、自动发码、并发认证或固定休眠。

测试辅助模块增加从已绑定回环端口创建 fixture 的入口，使三个服务可以相互引用；没有访问真实凭证和业务记录。

## 验证

通过 `python3 tools/backend_regression.py --case ...` 分两批只运行新增/失败项，7 项通过、0 项失败。覆盖：

1. WebVPN、INFO 两段各一次提交，HTML 成功与 HTTP 重定向两种确认方式。
2. 同一应用跨阶段及 `/0` 别名不重放。
3. 结果未确认、重复表单和 503 不开始第二段。
4. INFO 段失败或二次认证不重放任何一段。
5. 应用标识与查询参数、路径边界。
6. 两段完成后仍要求 CSRF 和账号绑定证明。
7. WebVPN 落地页呈现登录或二次认证时不能进入 INFO。

累计本地台账为 839 项通过、0 项失败，范围仍为 `local_backend_fixtures_only`。这是历史台账加本轮新增结果，不是当前源码的全量重跑，也不是真实账号线上验收。

`./backend-check.command --build-only`、`flutter build macos --debug --no-pub`、App 深层严格签名检查、Rust 格式检查和补丁检查均通过。新 framework 中已确认存在本次应用标识校验代码；没有重启正在运行的旧 App，也没有声称旧进程已经装载新代码。

门户修复阶段的 Rust 源码/终端构建指纹：`ffd6222c8ee6b5016c83edef6db0943acbd6f83ba9a1f48188a16282358accad`。前 5 项在修复版本通过，后 2 项在进一步收紧二次认证落地页边界的该版本通过；未重复已通过项。随后校外范围改动和真实验收的最终指纹见收尾记录。

## 匿名网络失败记录与性能边界

仅复验失败的匿名校园网出口状态：`./backend-check.command --case tunet_status`。该选择没有统一身份认证依赖，未输入账号密码、未登录或读取 App 会话。

新报告：`.local/backend-check/run-20260922T060632Z-fae431f40f144cc3be05729261527ba1/report.json`。只发出 1 次 GET，等待响应头约 20.002 秒后超时，0 次重试、0 限流等待，退出码 1。失败如实保留。

系统解析器和当前上游 DNS 都将 `auth4.tsinghua.edu.cn` 解析到 `198.18.0.0/15` 的代理常用保留地址，IPv6 为私有地址；IPv4 使用普通 Wi-Fi 默认网关，IPv6 无可用路由。环境代理变量和 macOS 系统代理均未启用。这些证据说明当前网络路径需要确认，不能仅凭它们断言校园服务器故障或某个具体代理配置错误；上游网关也可能负责转发这种地址。本轮未更改 DNS、代理、路由或网络设置。

新终端 `--plan` 确认固定间隔 0 ms、普通 HTTP 等待响应头上限 4、共享 Runtime 执行上限 1。已有性能专项台账中的 39 项 Rust、9 项 Python 均有通过记录，本轮只查看状态。不能把历史 76 次请求的约 12.5 秒非人工耗时当成当前网络或本次门户修复的实测速度。

用户随后确认当前使用校外普通网络。以下定向命令已在新的共享终端 Runtime 中完成，排除了原报告已通过的校园卡等业务，只补必要的当前会话依赖，并在请求前声明校园网出口项不适用：

```sh
./backend-check.command --off-campus --retry-failed \
  .local/backend-check/run-20260922T055042Z-de4c6196383f43a091854cc45a643b5c/report.json
```

新报告为 `.local/backend-check/run-20260922T062655Z-bfa3d6462c1b4c8f984724a94f533a57/report.json`，68 次 HTTP 请求，扣除输入等待后 49.326 秒，固定限流等待 0。线上门户通过的是已有本次 WebVPN Cookie 后的一次 INFO `checkSingle` 路径；双阶段各一次提交的分支仍以本地复现和回归作为直接证据，不夸大线上覆盖。

原终端和本次验收终端都已退出，没有可复用的内存会话。没有重启当前旧 App；磁盘上存在私有会话文件不等于已证明 App 会话有效。未创建或读取助手凭证仓库，未向文档、报告和测试台账保存真实密码、Cookie、ticket、CSRF 或业务正文。
