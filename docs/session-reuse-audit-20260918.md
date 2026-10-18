# 验证码次数、会话复用和可信设备审计

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

项目：`/Volumes/Rc20/Projects/shuimuli`。

## 结论和交付范围

“每个业务入口都重新输验证码”不是应当无条件接受的行为。已有目标 Cookie、已确认的 Rust 服务会话、学校支持的免密码 SSO 续接，都应先复用；只有学校确实发出新挑战才应询问验证码。

但“登录一次”也不意味着能把同一个 Cookie、CSRF、ticket 或验证码直接用在所有系统。WebVPN、INFO、学堂、校园卡和电费有独立的目标会话，必须经过各自允许的 handoff 和业务证明。

本轮已修复同一进程内多余的门户/校园卡认证入口，以及用户已授权情况下可信设备登记的解析与重复尝试问题。**终端跨次运行的稳定设备标识持久化修改被工具安全检查拦截，未应用、未换工具重试；终端仍不登记可信设备，也没有新增 `--trust-device` 参数。**不能将本轮交付描述为“终端以后保证只要一个验证码”。

## 参考实现依据

固定 checkout：`/Volumes/Rc20/Projects/thu_reference/thu-info-app`，提交 `1dd651b331d2401caa016e141ad12d00ca5375e6`。

| 源码 | 实际行为 |
|---|---|
| `packages/thu-info-lib/src/lib/core.ts::roamingWrapper` | 先执行业务读取，失败后才进入目标 roam；不是每个功能一开始都登录 |
| `core.ts::verifyAndReLogin` | 用 CSRF 和 `grjbxx` 返回的账号验证现有门户会话，再决定是否重新登录 |
| `core.ts::login` / `roam` | 顶层 WebVPN 登录和各目标应用漫游是不同阶段；目标仍可能要求二次认证 |
| `core.ts::twoFactorAuth` | 验证码通过后，经 `trustFingerprintHook` 同意调用 `saveFinger`，再消费成功回调 |
| `card.ts::assureLoginValid` | 先用 `getUserInfoFromToken` 检查当前账号，匹配时不执行 `cardLogin` |
| `apps/thu-info-app/src/redux/store.ts` | 复用持久化 fingerprint，向用户展示信任设备确认；设备数量上限交由用户管理 |
| `apps/thu-info-app/src/redux/slices/auth.ts` | 初始 fingerprint 是随机 UUID，随后由持久化状态恢复，而不是每个服务生成新的值 |

本轮没有同步远程仓库，因此上述结论针对本地已审核的固定版本，不冒充学校现网对所有账号的实时二次认证策略。

还离线执行了参考库实际的 `roamingWrapper`、`assureLoginValid` 和 `twoFactorAuth` 函数体，所有 I/O 使用合成响应。结果证明：健康业务读取不触发 roam；账号匹配的卡会话不触发 cardLogin；`saveFinger` 只返回 `{"result":"success"}` 时，参考库也接受它，而不要求额外的 `finger3`。

Oracle 代码和结果在 `.local/session-reuse-audit-20260918/reference-reuse-oracle.*`。参考源码、原真实报告和事件文件均记录 SHA-256，未改动。没有读取实际设备标识、持久化 Cookie 或用户凭证。

## 发现一：有密码时反而跳过已有门户会话

原 `ensure_portal_bootstrap_inner` 仅在 `primary_password.is_none()` 时执行已有门户 Cookie 检查。在正常终端登录后，密码短期仍在 Rust 内存里，因而直接打开目标 Identity 登录页，即使现有 Cookie 已足够，也会进入新的认证流程。

现在不论是否保有内存密码，都先通过现有 transport 验证目标 CSRF 和 `grjbxx` 账号。目标 jar 尚未初始化时允许一次受约束资源访问，然后再次取 CSRF。验证通过后直接缓存 `portal_bootstrapped` 和目标 CSRF。

只有明确登录失效或有限初始化后仍缺目标 CSRF等列举原因，才允许进入目标认证。网络错误、HTTP 服务错误、账号不匹配、结构不明、来源/路径拒绝、已消费 handoff 后失败，不成为“再提交密码”的理由。

已经证明的门户二次调用不发任何请求；尚未证明但 Cookie 完整时只进行必要的只读验证，不提交密码、不发验证码。

## 发现二：校园卡也因内存密码存在而跳过 Cookie 验证

原 `ensure_card_session` 同样只在没有内存密码时调用账号 probe。这与参考 `assureLoginValid` 的读取优先顺序不一致。

现在先读 `getUserInfoFromToken`，返回账号匹配当前 Identity 用户时，绑定卡会话并直接使用。随后再次 establish 可复用已证明的内存能力，不重复读或重新登录。

只有明确的 `campus_card_cookie_rejected` 且当前确有用户本轮提供的密码时，才进入卡应用登录。其他账号、HTTP 503、JSON/加密格式不明、网络错误等保持具体失败，不自动再次认证。

这并不把另一用户的卡会话算作可用，也不把 INFO 的 Cookie 随意变成校园卡 Cookie。仍使用各站点原本的 Cookie 域/路径规则和独立账号证明。

## 发现三：服务器已提供验证码挑战时，不应再发密码请求

目标登录页可能已经呈现二次认证，原分支仍尝试提取公钥并进入密码登录。现在门户和校园卡明确识别该挑战，沿用当前 Identity Cookie 上下文发现可用验证方式，不再用新的密码提交覆盖正在进行的挑战。

原有 `checkSingle` 免密码续接和显式目标 handoff 继续保留；只在服务器给出对应可信表单时执行，不伪造“已经信任”或“已经验证”的标志。

验证码发送仍需用户单独确认。这里没有照搬参考库里的自动发送、最多两次密码重试或异常后自动登录行为。

## 发现四：可信设备接口的成功判定多要求了一个字段

原 `parse_trusted_device_response` 要求成功响应必须带 `finger3`、`fingerPrint3` 或 `fingerprint3`。参考库只检查 `result`，因此没有附加字段的合法成功会被误报为 InvalidResponse。

现在 `finger3` 是可选的私有值：明确成功可记录为 Saved；响应内部同时给出成功与失败标记则拒绝，不能挑一个成功字段掩盖矛盾。仍区分设备上限、明确拒绝、无效响应和请求未确认。

`Saved` 表示服务确认这次登记，不表示以后任何服务都不得要求验证码。新的风控、设备状态或目标策略仍由服务端决定。

## 发现五：授权一次后，不应因后续服务挑战重复登记设备

原主认证可以按用户选择保存设备，服务级二次认证却没有继承该次选择；底层 saveFinger 也没有明确的一次尝试收据。

现在 runtime 只保留当前明确登录的 `trust_device` 授权，不从 Cookie、指纹存在或历史报告推断同意。主认证和服务二次认证均在验证码**实际通过以后**才能触发该登记，调用发生在成功回调之前，与参考步骤一致。

同一认证上下文共享私有的单次登记结果，发送前就占用尝试状态。主认证保存成功后，后续服务再要求验证码也不会再次保存；网络失败、超时、取消、设备上限或结果不明时，也不自动重放 saveFinger。

没有同意、验证码错误或验证码验证尚未确认时，不发登记请求。达到设备上限时不自动删除其他设备。退出/换账号会清除本轮授权和尝试状态。

这部分接在 App 已有的“信任设备”选择上，未改变 Flutter 页面、桥接方法或默认设置；终端仍以原有 `trust_device=false` 调用登录。

## 尚未完成：终端跨次运行的稳定设备标识

终端当前构造 runtime 时把设备 metadata 路径放在每轮新建的 `run-.../device-metadata` 下，因而不能依靠该设计稳定地在下次被识别成同一设备；更没有导入 App 的既有 Cookie。

本轮尝试添加稳定、私有的终端 metadata 路径时，代码写入被工具安全检查拦截。该改动没有落地，也没有改用 shell 或其他路径绕过。未读取或迁移旧指纹，未新建实际可信设备身份，未给终端暴露新的设备信任选项。

临时加入的终端授权钩子已撤回，`rust/src/api/cli_validation.rs` 与 `rust/src/bin/shuimuli_check.rs` 都和本轮修改前逐字节一致。重新编译的终端会使用本轮修正后的共享 runtime，但跨进程会话、指纹和可信设备策略仍是原来的状态。

因此仍有两个不同问题：同一轮内不必要的认证已得到修复；跨次测试的设备识别/免验证体验尚未完成。不会把后一项混在“全部修好”里。

## 可观察的复用日志

新增 `session_reuse_decision` 事件，固定 service 和 `reuse_result`：

```text
probe_existing        检查已有目标 Cookie
cookies_verified      账号与目标证明通过，复用成功
target_auth_required  有明确证据需要目标认证
no_reauthentication   本次失败不允许重新认证
mfa_required          目标实际要求二次认证
```

新增 `trusted_device_registration` 的固定 `trust_result`，区分 saved、limit_reached、rejected、invalid_response、request_unconfirmed。

日志不包含密码、验证码、设备指纹、finger3、Cookie、ticket、CSRF、完整 URL 或原始响应。负向日志测试确认任意动态值不能因使用新字段名而被写入。

## 验证与交付记录

21 项新增本地回归全部通过，其中首批 8 项先在修改前实际失败、再修复。原有 363 条 passed 记录逐项保持不变，没有重跑；累计台账 384 passed 不能冒充这轮全量现网验证。

新增测试包括：新鲜内存密码与健康 Cookie 同时存在时的零认证提交；门户初始化后的 SSO 复用；账号不一致/服务故障不重新登录；已有挑战不被密码覆盖；一个服务等待验证码时另一已证明服务继续可用；主/次认证共用一次设备登记；无授权/错误验证码不登记；取消和不明结果不重试；设备上限不自动删除；退出清理；固定日志词表。

当时的终端程序曾以离线计划模式重建，仅列出门户与校园卡会话检查，没有登录。`cargo check --offline --locked --all-targets --features terminal-check` 通过，既有未使用代码警告保留。该构建记录仅为历史证据。

修改限于共享 runtime、Identity 会话处理和安全日志词表，以及新增测试。未修改依赖、生成桥接、Flutter/Dart 或参考仓库源码。原生 App 构建与安装的最终状态记录在本轮审计目录的 `native-build-result.json`、`native-integration.json` 和 `verification-summary.json`。

原生构建已完成、退出码为 0，修复框架已安装到 `build/macos/Build/Products/Debug/shuimuli.app`。原有 3,713 个非 Rust 导出保留，FRB 哈希 `-189388060` 一致，完整 App 的 deep/strict 签名检查通过；Flutter kernel、Dart 动态库和 Flutter 引擎摘要不变。旧框架和签名资源有回滚备份，没有启动 App。上述安装不包含被拦截的终端稳定设备标识功能。

没有发起新的真实登录、验证码发送、可信设备登记或校园业务请求，也没有启动 App。一个验证码是否足以完成实际目标集，需要结合新的真实路由和学校实际挑战，不能由本地测试承诺。

## 当前验收入口

本文原有的 Shuimuli 终端复验命令已退役，不再提供可执行步骤。此处记录的会话复用结论属于历史结果；当前 Rust 后端回归与真实只读验收请按 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md) 执行。
