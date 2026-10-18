# 凭证生命周期修复与专项回归（2026-09-21）

## 范围

在 `/Volumes/Rc20/Projects/shuimuli` 修复 Rust 会话恢复、凭证撤销、服务证明和 Flutter 身份状态/导航；不改变公开 Rust bridge DTO，不手工编辑生成文件。本轮没有发起真实校园登录、发送验证码或读取真实密码/Cookie。真实服务器的闲置过期、验证码策略及账号权限不能由 loopback 测试替代。

原审计保存在 `.local/credential-lifecycle-audit-20260921/`；本次源代码备份、编译日志与执行摘要保存在 `.local/credential-lifecycle-repair-20260921/`。原始基线提交为 `d637333`。

## 已修复的闭环

### 1. 正常读取能够到达保存凭证恢复

门户先使用现有 Cookie/账号证明，再尝试可用的可信续接；只有**当前结果**明确进入密码边界，才读取账号、设备及学段匹配且用户 opt-in 的凭证。保存的密码作为局部变量使用，正常运行态不重新长期保留主密码。网络、路由、解析失败或结果不明的一次性请求不能授权密码重放。

校园卡和电费的独立目标认证也接入同一 Rust 私有凭证边界，各目标分别记录一次性尝试。成功通过目标业务证明后释放该目标的边界，后续独立过期仍可恢复。校园卡账户不匹配不会被当作重新提交密码的理由；明确的密码拒绝会停止自动认证并撤销保存凭证恢复资格。

主要实现：`rust/src/api/runtime.rs`、`rust/src/api/runtime_lifecycle.rs`、`rust/src/api/runtime_electricity_auth.rs`。

### 2. 统一恢复结果、重试许可和业务确认

Identity、INFO、Library、Learn、Registrar、CampusCard 的读取共享恢复结果；清理失效 adapter 后仍保留“已尝试/已失败”的上下文，不能把下一次读取误认为首次建立。

`RecoveryFailureKind` 区分安全探测暂时失败、需要交互、需要重新登录及结果不明。只有固定的暂时性故障类别、且 transport 的 `ReplayFence` 证明本轮没有潜在一次性请求，才允许在冷却后由后续读取发起新的探测；没有后台循环重放请求。服务器限流等待继续由统一 request gate 处理。

服务 handoff 成功后保留 `awaiting_business`，直到实际业务读取通过。原业务再次明确过期则清理证明、封闭本轮恢复，不把它重新算成另一次独立过期。嵌套恢复复用本轮刚完成的门户账号证明，避免 Registrar/Learn 或 Library/INFO 多次探测相同门户。

一次 cache-miss 的多个 Identity guard 共享失败结果，不再重复探测。启动时安全的只读 Cookie 探测遇到断网后，可以冷却后恢复；不再因为首次离线就永久消耗启动恢复机会。

### 3. 电费预取证明不会被清空

完整业务回归发现，预取余额消费时 `(value, None)` 被当作清除 `electricity_proof` 的指令，导致读取成功后丢失服务证明。现在 `None` 只表示“没有新的替代证明”，保留已安装的 adapter-bound 证明；返回 live 余额前再次验证匹配。下一次实时读取直接复用会话，不重新认证。

电费读取及二次认证完成使用同一经过校验的 Runtime 部署配置，不再在恢复中混用另一组硬编码来源。映射路径和直接回调仍受原白名单约束。

### 4. 退出具备持久、跨 Runtime 的撤销边界

新增无账号/凭证内容的 `campus-auth-authority-v1.json`，记录授权世代及撤销标志。Runtime 在恢复/显式登录时持有 `SessionLease`；旧请求不能临时附着到新的登录世代。

显式退出先清内存并关闭本 Runtime 的快照写入，再持久化撤销标记，最后清理凭证与会话文件。凭证或会话文件清理失败时，撤销标记仍能阻止下次启动恢复，并在界面保留清理警告；若连撤销标记所在存储本身都不可写，则明确报告未完整完成，不能保证尚未写入磁盘的撤销在重启后生效。

响应级 Cookie 快照写入、配对恢复读取以及凭证读取/保存均检查持有的世代。另一个旧 Runtime 收到响应不能重新创建已撤销的会话；旧窗口的重复退出也不能撤销另一个窗口新建立的登录。

取消自动续接会在新的认证请求之前撤销恢复定位信息，即使后续登录失败也不恢复旧 opt-in。账号切换清理旧账号的定位上下文。会话、凭证及授权锁争用以存储失败返回，不无限阻塞整个 Runtime。

主要实现：`rust/src/session_authority.rs`、`rust/src/session_persistence.rs`、`rust/src/credential_store.rs`、`rust/src/transport.rs`。

### 5. 后端状态可靠到达 Flutter 和导航栈

`RuntimeOperationLifecycle` 为真实 bridge 业务操作和随后的 Rust 本地状态快照串行化。成功、错误和 stale-cache 返回都会发布脱敏的认证状态；Flutter 不分析 Cookie、重试密码或自行判断服务证明。

显式登录/退出会立即更新操作世代，排队和晚返回的旧操作不能覆盖新的账号状态。Controller 同样阻止晚返回的登录/验证码结果覆盖已完成退出。已确认过期返回受限缓存主界面；需要二次认证则显露当前验证页，并移除遮挡它的旧业务路由，不把现有挑战改成重新输入密码。

账号切换/在线状态结束时，清理旧页面及旧账号的内存概览/目录投影。前台恢复只同步 Rust 本地状态；页面需要数据时继续由 Rust 决定缓存、只读请求及有界恢复。退出清理失败的固定警告会保留到退出后的界面。

主要实现：`lib/data/runtime_lifecycle.dart`、`lib/data/campus_runtime.dart`、`lib/state/campus_auth_controller.dart`、`lib/app.dart`、`lib/features/auth/session_lifecycle_observer.dart`。

## 预期用户行为

| 当前情况 | 客户端行为 |
| --- | --- |
| 服务端明确过期，Cookie/可信续接可用 | 恢复必要服务，重试原只读请求一次 |
| 当前密码边界，存在匹配的保存凭证 | 在 Rust 内使用一次，完成账号/服务证明再继续读取 |
| 没有可用保存凭证或密码明确被拒绝 | 结束相应在线认证，停止自动认证，回登录入口或受限缓存主界面 |
| 需要二次认证 | 显示当前挑战，等待用户选择/输入；不自动发送验证码 |
| 断网、503、429 等普通故障 | 不错误退出有效账号；只在安全条件下冷却后新探测 |
| 一次性认证/跳转结果不明 | 停止本轮自动链，保留明确错误，等待显式重新建立 |
| 恢复后的原请求再次过期 | 失效新证明并结束该周期，不形成认证循环 |
| 用户主动退出 | 内存退出、持久撤销、阻止旧 Runtime/响应复活；存储失败明确显示 |

“账号过期但仍能看缓存”不等于“在线认证仍有效”；本地 Cookie 快照的保留期限也不等于服务器已续期。恢复主要在真实读取需要时进行，不通过固定频率后台登录维持会话。

## 专项测试入口

Shuimuli 保留的入口只运行 Flutter 生命周期契约，不访问校园服务、不读取真实凭证，也不执行 Rust 测试：

```bash
# 查看 Flutter 本地生命周期计划
python3 tools/flutter_lifecycle_check.py --plan

# 只运行新增或失败的 Flutter 用例
python3 tools/flutter_lifecycle_check.py

# 查看当前源码与历史通过记录；显式重验源码变化时使用 --current
python3 tools/flutter_lifecycle_check.py --status
python3 tools/flutter_lifecycle_check.py --current
```

Rust 生命周期 fixtures 与所有 Rust 后端回归现由 TsinghuaKit 管理；计划、运行和状态命令见 TsinghuaKit 的 `docs/backend-check.md`。两套工具均为离线测试，不替代真实只读验收；后者也不能用历史测试结果冒充当前账号或服务状态。

本地生命周期 fixtures 不使用真实 App 凭证，不需要交互登录。Rust 测试在 TsinghuaKit 的隔离目录中运行；Flutter 使用合成 Gateway 与实际页面/Controller。已经完成但源码摘要不同的通过项标记为历史证据，默认不重复执行；只有显式 `--current` 才重验源码变化的本地契约。

## 已验证覆盖

本轮新增 Rust 29 项、Flutter 14 项，以及测试工具解析/证据检查 7 项，均分批通过。原审计中 7 条 Rust、2 条 Flutter 失败契约已迁入正式测试并通过；原审计已通过的对照没有重复执行。

Rust 覆盖正常业务入口的 Cookie-only 两次独立过期、门户密码恢复至原业务读取、校园卡两轮保存凭证恢复、电费保存凭证恢复及预取后连续读取、第二次过期封闭、防重复探测、嵌套门户证明共享、安全冷却、一次性 POST 不重放、启动离线恢复、无 opt-in、学段不匹配、密码拒绝、二次认证完成释放边界、退出清理失败/重启、跨 Runtime 写回阻断、旧窗口退出、锁争用、授权文件异常和终态提示保留。

Flutter 覆盖业务过期同步、二次认证路由、状态事件订阅、stale-cache 状态发布、操作与状态串行、排队/晚返回结果失效、账号切换后重建、晚返回登录/验证码不能恢复已退出身份、退出清理警告，以及状态不可用时不伪造成功。

工具测试确认只有已执行完成的非跳过用例才算通过；缺失完成事件、失败、隐藏加载项和未选中项不会制造通过记录。

执行台账：
- Rust：`.local/backend-regression/results.json`（筛选 `::backend_repair_lifecycle_`）。
- Flutter：`.local/credential-lifecycle-check/flutter-results.json`。
- 工具：`.local/credential-lifecycle-repair-20260921/runner-tests.log`。
- 构建/分析：`.local/credential-lifecycle-repair-20260921/release-validation.json` 及同目录各阶段日志。

这是分批执行的本地契约证据，不是全产品全量套件在同一个源码指纹下重新运行的结果，也不是当前真实账号线上验收。报告中的源码摘要与历史标记保留此区别。

## 应用交付边界

正常 macOS Debug 构建产物路径为 `build/macos/Build/Products/Debug/shuimuli.app`。本轮不启动 App、不终止当前用户实例，不通过构建步骤发起认证；已经运行的进程不会热切换为新 Rust/Dart 实现。使用新构建需结束旧实例并重新打开该产物。

## 2026-10-04 追加：整个 App 返回登录页

用户确认本次问题是整个 App 回到校园账号登录页。旧 App 的脱敏日志显示：22:12:58（UTC+8）WebVPN 返回登录边界，后端读取已保存凭据并发起一次自动认证；认证 POST 及后续 OAuth/WebVPN 请求已有响应，但最终未通过认证证明，Identity 回到 anonymous。22:13:00 的恢复调用没有再次探测，22:13:08 的手动登录成功。旧日志只保留了 `other`，不足以确定当时回调的具体失败分类。

本次修正：

- 对照 THU Info `core.ts::login` 和 App 的 `clearCookieHandler`：确认需要重新进行主认证后，清理 Identity、OAuth 和 WebVPN 认证上下文；保留按域/映射路径独立限定的业务 Cookie，业务状态继续需要实际账号证明。不会把“保留 Cookie”说成网络自助会话必然有效。
- 自动认证回调结果不明确时，保留一次只读账号核对的机会。只读取当前 Cookie 对应的 INFO CSRF/账号，不能重放密码 POST、验证码或旧回调；普通网络故障遵循后端退避。核对通过后释放因主认证未确认而等待的服务，单独失败的服务认证仍保持自己的限制。
- 增加 Rust `session_recovery_requires_login()`。Flutter 使用明确的原生结果决定是否显示密码表单，删除“没有 retryAfter 就强制登录并永久停止恢复”的推断。晚到的 authenticated/二次认证状态也不会被服务错误回调改成 signedOut。
- Identity 失效时不再同时发布 `overview_available=true`，避免合法的过期状态被 Dart 契约校验拒绝。
- 增加主认证失败的固定日志分类；不记录账号、密码、Cookie、ticket 或页面原文。

验证与交付：Dart 相关文件静态分析通过，Rust App bridge `cargo check` 通过，macOS Debug App 构建通过，生成桥接与动态库 hash 校验通过。旧 App 已关闭，新 App 已启动；22:35:38 启动恢复记录为 `cookies_verified`，后续待办、学术概览、成绩和电费读取完成，一卡通 Cookie 证明通过，本次启动没有重新提交校园账号密码。

另外一次同 Runtime 的网络自助只读请求返回了 `usereg_session_expired`；当前网络自助状态为 expired，校园账号仍为 authenticated。这项独立会话尚未恢复，不能把此次校园账号启动恢复当作网络自助也已通过。

本次未运行测试套件，未完成下一次服务器自然失效后的整周期观察；上述记录只证明本次编译、启动和实际读取，不代表长期续期验收已经完成。构建/启动日志位于 `.local/auth-recovery-20261004/app.log`，其中调试连接地址不能公开输出。
