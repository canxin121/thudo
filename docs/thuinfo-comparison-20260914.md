# THUInfo / Shuimuli 后端协议对比与修复（2026-09-14）

## 依据与边界

本轮核对的上游仓库是 `thu-info-community/thu-info-app`，通过 GitHub API 固定到提交 `e684cf63bb76835fe6f86b6f81a766fedf038a4c`（提交时间 2026-09-12T11:20:34Z）。核心认证、网络、校园卡、常量和库入口文件与本机已有快照逐字节一致，因此不能把当前故障归因于“参考代码过旧”。本轮源码副本及提交元数据在 `.local/thuinfo-compare-20260914/reference/`。

仅阅读 THUInfo 的公开源码。没有读取 THUInfo App、浏览器或 Shuimuli 的真实凭证；没有读取、解析、复制或导出 `campus-session-v1.json` 原始内容。真实会话只允许 Shuimuli 自己的 Rust Runtime 恢复。

## 核心差异

| 项目 | THUInfo 的实际行为 | Shuimuli 原行为 / 本轮处理 |
| --- | --- | --- |
| 分阶段登录 | `core.login` 先 WebVPN OAuth / Identity，再 `roam(id,10000ea...)` 进入 INFO 门户；每段有独立 Cookie 副作用 | 保留分阶段边界；恢复时先验证已保存的门户 Cookie，不先进入目标应用密码页 |
| 已有会话检查 | `verifyAndReLogin` 用 `getCsrfToken()` 后访问 `USER_DATA_URL`，检查 `object.ryh === helper.userId` | 新增相同路径的账号绑定证明；校验来源、路径、查询参数、HTTP 与 JSON，不将任意 200 页面视为成功 |
| INFO 新闻 | `news.getNewsList` 使用 `policy=undefined`；直接取 INFO CSRF 后读新闻接口 | 原来把 `F315577F5BF20E1B1668EDD594B2C04F` 用作 INFO 登录目标。该值在 `basics.getUserInfo/naiveSendMail` 中是邮箱漫游，后续使用 Coremail。现已移除此误用 |
| WebVPN 下游 CSRF | `getCsrfToken` 从 `/wengine-vpn/cookie?method=get&host=info.tsinghua.edu.cn&scheme=https&path=/f/info/gxfw_fg/common/index` 的正文提取 `XSRF-TOKEN` | 不再使用该响应的 WebVPN 根域 Set-Cookie 或旧根 Cookie 作为 INFO CSRF 的替代。刚取得的目标 CSRF 在 Rust 内传给新闻证明，避免重复引导请求 |
| 校园卡 | `assureLoginValid` 先 JSON POST `getUserInfoFromToken`，必要时才 `cardLogin`；业务请求使用响应中的 `loginuser` 作为 `idserial` | 恢复后的 Runtime 先验证卡服务 Cookie，并严格绑定当前 Identity 用户。失败不自动重放 POST，也不清空 Identity / INFO / Learn |
| 图书馆区域列表 | `library.getLibraryList` 使用 `policy=undefined`，直接读取固定映射下 `/api.php/areas/1/tree/1`；预订 access_token 的 Identity 登录是另一条功能链 | 区域树读取不再先进行无关 onlineAppRedirect；保留结构化响应证明，不把区域读取等同于预订授权 |
| 电费 | `dorm` 的 `0a993.../1` 是 `policy=id` 的目标路径；`roamingWrapper` 先尝试业务读取，失败才漫游 | 不再把包含 `/1` 的 Identity 路径作为 INFO yyfwid。先用现有 Cookie 访问准确的 WebVPN 电费映射，再由 ASP.NET 业务页结构证明结果 |
| 教室 | `basics` 使用 `policy=default` 和 `40470BB47E0849E9EF717983490BC964`，再读取教室页面 | 当前 Shuimuli 的 INFO additional_roaming 用法与此分类相符，本轮不为确认而发额外请求 |
| 课表 / 成绩 | THUInfo 用 INFO `default` 漫游及分学段应用选择器；Shuimuli 使用 Learn 的 ALL_ZHJW 路径与 Registrar 专用证明 | 是不同协议路径，不能把选择器直接互换。尚不能据对方页面可用认定 Shuimuli 全部学术读取已通过 |
| Learn / 待办 | THUInfo 有 Learn 首页/学期相关读取，但不能据此覆盖 Shuimuli 独立 Learn 课程和作业适配器的所有契约 | 保留 Learn 的专用课程首页、CSRF、学期和逐课程作业验证；新批次复用已读取课程，避免重复请求 |
| Overview | 聚合前各服务必须有真实结果或明确失败 | 不请求已通过输入来制造新的 Overview 通过记录；原有 partial/full 聚合契约保持在 Rust |

## 为什么不能逐行照搬

THUInfo 的 `InfoHelper` 保留 `userId/password`；`verifyAndReLogin` 和 `roam(id/card/...)` 可以用密码重新加密并提交认证。公开 App 源码的 `redux/store.ts` 还显示 Android/iOS 的 auth reducer 使用系统安全存储。其“无需再次手工输入”不等价于“从不重新使用密码”。Shuimuli 只在用户明确选择后，由 Rust 写入自己的加密私有凭证文件；Flutter 不读取密码，也不把可信设备指纹当成密码或重放一次性 ticket。

THUInfo `roamingWrapper` 有捕获错误后重登/再次漫游逻辑，若干业务请求使用 Promise.all，Node 网络分支使用平坦 Cookie 表。本轮不复制这些策略：保留 Rust 的域/路径 CookieStore、跨域跳转白名单、进程级至少 2 秒节流、429/503 Retry-After、串行线上验证和失败 POST 不重放。

## Rust 修改

`rust/src/info_session.rs`：新增门户账号证明、无邮箱漫游的 INFO 新闻会话建立、目标正文 CSRF 选择，并拒绝将 Identity 路径传给 INFO additional_roaming。

`rust/src/api/runtime.rs`：恢复时使用门户账号证明与校园卡 Cookie 证明；删除错误的 INFO 邮箱选择器；图书馆区域树与电费使用已核对的只读映射直接证明。所有请求仍复用同一个 `CampusHttpTransport`。

`rust/src/live_validation.rs`：增加有限集合的 `portal_resume_*` 阶段码。账号对象、Cookie、CSRF、HTML、服务端错误原文均不进入 ledger。

## 验证规则与结果位置

历史 46 个 passed 用例未运行，其 ledger 条目与本轮开始时逐项一致。本轮新增 8 个回归全部通过，ledger 现为 54 passed、0 failed：覆盖门户账号匹配/拒绝、门户证明到新闻恰好 3 个请求、正文 CSRF 优先、校园卡恢复只发一次证明、固定 reason 集合、图书馆/电费只读入口、错误 yyfwid 无请求拒绝，以及目标 CSRF 不得覆盖 WebVPN 根 Cookie。每个通过项在之后的执行中都没有重跑。

本轮 App 原生 ABI、Dart 源码/二进制指纹、签名与真实验证前后记录放在 `.local/thuinfo-compare-20260914/`。离线测试通过不等价于校园线上功能已经通过。真实验证结果另行补充，不预先宣布成功。

## 对比源码定位

上游 `packages/thu-info-lib/src/lib/core.ts`：login、getCsrfToken、roam、verifyAndReLogin、roamingWrapper。

上游 `packages/thu-info-lib/src/lib/card.ts`：assureLoginValid、cardLogin、fetchWithParse。

上游 `packages/thu-info-lib/src/lib/news.ts`：getNewsList / searchNewsList；`basics.ts`：getUserInfo、naiveSendMail、getReport、getClassroomList；`library.ts`：getLibraryList / getAccessToken；`dorm.ts`：getEleRemainder；`schedule.ts`：教务应用选择器。

上游 `packages/thu-info-lib/src/utils/network.ts`：React Native 原生 fetch 与 Node 手动重定向分支；`constants/strings.ts`：上面各入口的实际路径。


## 本轮第一次真实验证（2026-09-14T05:52Z）

App 自己恢复会话后执行一个串行批次，恢复诊断仍为 `restored`。原 `identity_session` passed/attempts=1 完全未变。Portal 现在明确为 `portal_resume_csrf_missing`：请求到 WebVPN 的目标 Cookie 正文后，没有获得 INFO CSRF，尚未调用 grjbxx。校园卡直接服务证明返回 `campus_card_session_unconfirmed`，未重放 POST，未继续交易读取。Learn、INFO、Registrar、Library、Classroom、Electricity 均因 prerequisite unavailable 没有发起下游请求。

这证明先前的错误漫游已被移除，但也证明“本地会话文件恢复成功”不等于“每个目标系统 Cookie 均已建立”。因此追加 Cookie-only 的门户恢复续接：WebVPN → OAuth → Identity → INFO，逐跳共享原 transport；仅服务器实际提供的严格同源 checkSingle 表单可提交一次，不提供密码参数、不执行页面脚本，不把终点 200 当作认证成功。后续仍必须获取 INFO CSRF 并验证 grjbxx 当前账号。

为避免复测本轮未改动的校园卡接口，调试验证增加 `THYOU_BACKEND_LIVE_CASES`（TsinghuaKit 保留的历史诊断标识）的精确固定 case 名选择；无效 case 列表直接停止，历史 passed 仍然跳过，选择范围不会被写入业务 ledger。该功能不影响正常业务行为。第二批只验证门户恢复及其未通过的依赖，不执行 Identity 旧通过项或校园卡接口。


## 门户续接后定位到的解析错误

第二批限定门户及依赖的实际请求到达 Identity 页面，但返回 `portal_resume_credential_page_rejected`。该流程没有提交密码，因此不能把此阶段码解释为用户密码错误或全部 Cookie 失效。

进一步静态检查发现原 `find_failure_marker` 将空 `errorMsg/loginError` 元素的“存在”直接当作凭证错误，`parse_html.visible_text` 又把 `hidden` / `display:none` 区域中的默认报错文案纳入可见错误判断。这与参考实现针对实际反馈/显示状态的处理不同。

新增两项 regression 先在未修复代码上实际失败，然后修复为：非空明确错误字段才作为错误证据；隐藏的默认说明不进入可见错误文本；真实非空隐藏协议输入、`loginInvalid=true` 与可见错误仍然阻断；CSRF/公钥等隐藏协议字段不因视觉隐藏而丢失。两项新测试随后通过，未运行任何历史 passed 测试。加上 Cookie-only SSO、严格跳转和 live 精确选择的四项新增测试，本轮新增共 14 passed，累计 60 passed。

新增/修改源码另包括 `rust/src/portal_resume.rs`（受限 Cookie-only SSO）、`rust/src/identity_client.rs`（模板证据解析）、`rust/src/identity_execution.rs`（只携带导航结果、不是认证 proof 的内部响应构造器）和 `rust/src/lib.rs`（私有模块注册）。


## 显式成功导航与通用提示的优先级

进一步对齐公开实现：初始 Identity GET 返回实际同源 checkSingle POST 表单时，单独的通用“登录失败”模板提示不能被当成已经失败的 POST；但具体验证失败、明确失效、验证码和二次认证仍阻断，已提交后的相同表单不允许重放。显式成功标记加白名单服务跳转可优先于残留通用提示/原表单，仅用于继续导航；真正认证仍必须通过 INFO CSRF 与账号证明。该窄范围导航规则新增两项回归并通过，最终新增 16 passed、累计 62 passed。

最后一次限定门户的实际验证于 2026-09-14T06:27:27Z 完成，仍是 `portal_resume_identity_failure`。不能据此宣称 INFO、Learn、Registrar 或其依赖已经可用，也不能据此断言所有 Identity Cookie 已真正失效。此次没有使用密码，没有重跑历史 Identity case，校园卡自首次失败后没有再次请求。后续 root 失败的依赖仅记录 prerequisite unavailable，不发起各自业务请求。

本轮共进行了四个低频、按修复分开的 live 批次：首批直接验证现有 Portal/Card Cookie；第二批验证新增 Cookie-only 门户 SSO；第三批验证已复现的空/隐藏错误模板修复；第四批验证显式成功导航与通用提示的优先级。App 最初未运行；后面三次重启仅用于装入已编译的新 Rust framework。它们不是已经 passed case 的复测。当前仍未达到全部后端稳定工作的验收目标。

## 最终核对记录

最终机器可核对记录：`.local/thuinfo-compare-20260914/verification-summary.json`。

本轮新增 16 项通过，回归总数 {'passed': 62}；历史通过条目和原 Identity live 通过记录均未改变。Dart 源码、Dart 二进制与桥接接口未修改；原生 ABI 3,713 个既有导出保留，签名验证通过。

恢复诊断：`restored`；最终读取时 App 运行：`True`。调试验证批次完成后暂停自动请求，不能将该调试状态或离线通过数当作所有线上服务已通过。

| Case | Status | Attempts | Reason | Updated at (UTC) |
| --- | --- | --- | --- | --- |
| `campus_card_account` | failed | 10 | `campus_card_session_unconfirmed` | 2026-09-14T05:52:31.422260Z |
| `campus_card_transactions` | failed | 10 | `prerequisite_unavailable` | 2026-09-14T05:52:31.429570Z |
| `classroom_buildings` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.245273Z |
| `electricity_remainder` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.250648Z |
| `identity_session` | passed | 1 | `none` | 2026-09-13T15:50:42.096510Z |
| `info_news` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.219991Z |
| `learn_courses` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.210093Z |
| `learn_todos` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.214896Z |
| `library_area_tree` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.239648Z |
| `overview_live_inputs` | failed | 13 | `overview_inputs_incomplete` | 2026-09-14T06:27:27.255914Z |
| `portal_bootstrap` | failed | 11 | `portal_resume_identity_failure` | 2026-09-14T06:27:27.203485Z |
| `registrar_exams` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.234655Z |
| `registrar_grades` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.229869Z |
| `registrar_schedule` | failed | 13 | `prerequisite_unavailable` | 2026-09-14T06:27:27.224929Z |

`prerequisite_unavailable` 表示未继续请求下游；attempts 是验证轮次记录，不等于线上请求数量。最后几轮限定门户及依赖，校园卡自首次直接证明失败后没有再次请求。
