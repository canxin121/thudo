# Shuimuli 协议与许可证基线

本记录用于指导 Rust 适配器设计。它只记录协议事实、差异和许可边界；具体登录和请求实现必须在编写时再次用近期源码、公开页面或 fixture 验证。核验日期：2026-09-11。

## 结论

统一身份认证、网络学堂、INFO、USEREG 校园网自助服务和 TUNet/srun 是五组不同的协议。它们可能共享账号或登录跳转，但 Cookie 作用域、CSRF、表单编码、路由、响应形态和摘要算法不同。Rust 中要为每组协议创建独立 client，Flutter 只调用高层 facade。

所有外部路由都应视为可变 profile。WebVPN 长目标映射、统一认证 app id、二次认证 action、教务 JSONP 路由和 TUNet callback/摘要参数都不能写成跨服务的全局常量。

## 已核验的入口和差异

| 能力 | 入口或关键步骤 | 需要保留的差异 |
| --- | --- | --- |
| 统一认证 | `id.tsinghua.edu.cn/do/off/ui/auth/login/form/{appId}/0`，提交 `/do/off/ui/auth/login/check` | `appId` 属于登录入口 profile；常见字段有 `i_user`、`i_pass`、`fingerPrint`、`fingerGenPrint`、`fingerGenPrint3`、`i_captcha`、`singleLogin`。不同实现分别使用 multipart 或 URL encoded 表单。 |
| 二次认证 | `/b/doubleAuth/login` | `FIND_APPROACHES`、`SEND_CODE`、`VERITY_CODE`、`VERITY_TOTP_CODE` 与 `wechat`、`mobile`、`totp` 等值并不一致，必须由服务能力决定。 |
| 网络学堂漫游 | 当前 profile 为 `learn.tsinghua.edu.cn/f/j_spring_security_thauth_roaming_entry`；旧部署也可能使用 `/b/...?...ticket=...` | 统一认证成功页可能提供带 ticket 的一次性入口，也可能只提供无 ticket 的 Cookie-backed 入口。两种形态都必须经过 allowlist、最终来源和 Learn 页面 CSRF 证据；未登录页面可能 HTTP 200，因此不能只看状态码。 |
| 网络学堂课程 | 学生 `/b/wlxt/kc/v_wlkc_xs_xkb_kcb_extend/student/loadCourseBySemesterId/{semester}/{lang}`；教师使用 `/b/kc/v_wlkc_kcb/queryAsorCoCourseList/{semester}/{coCourseIndex}` | 学生/教师路径和表单不同；部分接口把业务参数放入 JSON `aoData` 字段。`CourseRole` 应进入类型系统。 |
| 网络学堂公告 | 学生 `/b/wlxt/kcgg/wlkc_ggb/student/pageListXsbyWgq`、`pageListXsbyYgq`；教师 `/b/wlxt/kcgg/wlkc_ggb/teacher/pageListbyWgq`、`pageListbyYgq` | 这是课程公告协议，不是 INFO 新闻。四个路由均使用 POST，课程 ID 放在 `aoData` JSON 数组，绑定的 Learn CSRF 放在 query；成功必须是 `result: "success"` 且 `object.aaData` 或 `object.resultsList` 为数组。 |
| 教务课表 | 先通过网络学堂 `/b/wlxt/common/auth/gnt` 获取 `ALL_ZHJW` ticket，再访问 `zhjw.cic.tsinghua.edu.cn/j_acegi_login.do` | 课表接口是 JSONP，通常按 `bks/yjs` 分支和日期范围查询；第一版采用 28 天分块，并把 JSONP 解码作为通用 transport 能力。 |
| 教务成绩 | 使用已有 Registrar Cookie session 请求 `/cj.cjCjbAll.do` | 本科和研究生使用不同 `m` 参数及表格列布局；响应是 HTML，没有 28 天窗口。`CampusLiveDataSource::list_grades()` 负责执行已有 session 的 GET，runtime 只通过安全的 `CampusGradeReportDto` 向 Flutter 暴露清洗结果。 |
| INFO | `/b/yyfw/vyyfwxx/info/portal_fg/common/onlineAppRedirect` | 请求需要 `yyfwid`、`_csrf`、`machine=p`；响应返回 roaming URL。WebVPN 长 host mapping 是代理细节，不是稳定业务 API。 |
| USEREG | `/site/captcha`、`/site/validate-user`、`/login`、`/home/delete`、`/certification` | `LoginForm[...]`、`CertificationForm[...]`、`_csrf-8800` 和设备参数属于 USEREG client，不能复用 TUNet client。 |
| TUNet/srun | `auth4/6.tsinghua.edu.cn/cgi-bin/get_challenge`、`srun_portal`、`rad_user_info` | auth4/auth6、IPv4/IPv6、`ac_id`、GET/JSONP 与 POST/form、callback 名和外层密码摘要存在实现差异。`rad_user_info` 也有逗号字段和 JSONP 两种解码路径。 |

当前探测还确认：统一认证页面包含 `sm2publicKey`；auth4/auth6 的 challenge 返回 `SRunCGIAuthIntfSvr V1.18 B20250403`；WebVPN 当前会跳到运行时生成的登录应用路径；网络学堂失效页仍可能返回 200。bootstrap 必须沿 WebVPN → OAuth → identity 动态页面链路复用同一 Cookie transport，并把首次页面取得的公钥交给后续 POST，不能重复 GET 一次性签名登录 URL。实现时不能用状态码单独判断登录成功。

## 当前实现进度

仓库中的 Rust 层已经把下一阶段 adapter 所需的可测试边界落下来：

- `transport` 提供独立 Cookie jar、超时、GET query、POST form/JSON、HTTP 状态错误和严格 JSONP 解码。JSONP 解码会校验 callback、空 payload、尾随内容和 JSON payload。
- `protocol` 提供服务 ID、会话状态、ticket、CSRF、二次认证方法、课程角色和本科/研究生学段模型；ticket 与 CSRF 的 `Debug` 输出会脱敏，secret token 和完整 `ServiceSession` 不实现 serde。
- `identity` / `identity_client` 保存统一认证 app id、表单字段名、表单编码、二次认证 action、SM2 公钥和登录页证据模型。client 不保存密码；URL encoded 表单只接受调用方提供的短生命周期 wire 值，multipart 保持 bodyless request plan，并由 execution 层在发送时生成边界和 body。`identity_session` 在获取页面公钥后调用 RustCrypto SM2 PKE，输出近期实现要求的未压缩 `04` 前缀 C1 和 C1C3C2 wire value。
- `learn` / `learn_client` 将学生/教师课程列表路由分开，同时支持带 ticket 的一次性 roaming 和当前统一认证常见的无 ticket Cookie-backed roaming；两种请求都通过共享 Cookie transport 执行，严格提取页面 CSRF，映射课程 JSON，并在 HTTP 200 页面中区分已登录、失效和未知状态。
- `learn_session` 通过共享 Cookie transport 执行 identity ticket 或 Cookie-backed 入口，并且只有在 HTTP 200 页面提供可靠 CSRF 证据时才把 `ServiceId::Learn` 推进到 authenticated；未知页面、失效页和非成功状态都会取消本次认证。
- `registrar` / `registrar_client` 将本科/研究生 JSONP 路由分开，用 28 天窗口规划课表请求，把 ALL_ZHJW ticket 交换与严格的裸文本/双引号响应解析、教务登录和课表业务错误分开；`registrar_session` 只有在课表 JSONP 成功解码后才推进 Registrar session。课表响应只作为课表/日程读取，不能按标题或分类推断考试。独立考试页面使用 `/jxmh.do?url=%2Fjxmh.do&m=bks_ksSearch`，由 `RegistrarVerifiedExamPageProfile` 和固定九列表格 parser 单独校验；研究生、旧 JSONP 和未确认日期筛选继续 fail closed。
- `registrar_academic` 已注册并重新导出，为成绩报告保留独立的本科/研究生 GET profile 和严格 HTML 表格 parser；它不复用课表的 28 天窗口，也不重复实现 Registrar Cookie/session 建立。`CampusLiveDataSource::list_grades()` 使用已有 Registrar Cookie-aware transport 执行该 profile，`CampusRuntime::load_grades()` 再映射为不含 HTML、Cookie、ticket 或 CSRF 的 `CampusGradeReportDto`。同一 transport 还提供本科考试页面读取，`CampusRuntime::load_exams("", "")` 映射为不含课表 timestamp 的严格 `CampusExamReportDto`；非空日期参数不会发请求。成绩和考试路径都有本地 parser、DTO、runtime 与 Rust bridge 测试，但真实账号线上验证仍未完成。
- `campus_live` 将网络学堂课程 JSON 和教务 JSONP 课表映射到同一 `CampusDataSource`，两者通过教务 client 持有的 Cookie transport 执行；`learn_todos` 使用同一个共享 Cookie transport 和绑定的 Learn CSRF，读取三个学生作业列表并将截止时间映射到 `CampusTodoSource`。Learn-only runtime 在 Registrar 尚未建立时也构造这个真实 todo source；此时的 `RegistrarClient` 只作为共享 transport 的持有者。普通 todo 读取遇到 provider failure 会返回错误，显式 report 才保留部分记录与失败分类；未配置或失败的待办不会伪装成空列表。`LearnAnnouncementSource` 使用同一 Learn Cookie/CSRF 边界读取四个课程公告 route，并严格区分成功数组、业务失败和登录失效，不回退到 INFO 新闻。概览通过 `CampusOverviewSections` 返回分区错误；`CampusOverviewResolver` 负责 live-first、日期匹配、fresh/stale cache fallback 和仅缓存完整 live 响应。runtime 会按账号派生缓存文件名，避免多个登录账号共用同一概览缓存。Learn 的 `read_schedule` 因此是共享概览数据能力，不是独立的 Learn schedule adapter；INFO/news 仍是独立协议，Learn 公告 Rust adapter 已接入 live source，但尚未接入 Flutter 或 service catalog。
- `identity_execution` 负责统一认证登录页、URL-encoded 登录和显式 multipart 登录计划的 Cookie-aware 执行，并保留“只接受已验证 wire password”的边界；`identity_session` 在登录提交后只凭同源、允许 handoff path 中的 anchor 继续认证：若入口带 ticket 就绑定 ticket，若入口无 ticket 就必须实际 GET 该 allowlisted handoff 并保留共享 Cookie 会话，绝不从成功文案或普通 HTTP 200 伪造 ticket。成功页解析同时支持 allowlist 内的 anchor、WebVPN Learn wrapper、WebVPN OAuth `lbredirect` 产生的编码根 wrapper、隐藏表单、受控静态脚本、meta refresh 和 `redirect2Jsp` 回调；二次认证 JSON 返回的 `checkSingle` 也作为精确的、无 ticket 的同源 continuation 被 GET，但只有此前的二次认证 proof 才能把它转成 identity handoff proof。OAuth 只允许 `/thu-oauth/`、`/lb-auth/` 路径，WebVPN 的 ticketless Cookie handoff 只允许配置的 `/`、`/login` 和编码根 wrapper 路径，WebVPN ticket 只允许 Learn roaming wrapper。primary 登录触发二次认证时保持同一 Cookie session，支持 `FIND_APPROACHES`、`SEND_CODE`、`VERITY_CODE` 和 `VERITY_TOTP_CODE`；当前公开客户端在只有手机号证据时发送 `type=mobile`，显式返回旧式 `hasSmsBool` 时才使用 `type=sms`，`hasMobileBool` 则使用 `type=mobile`。并在 redirect 页面再次检查 handoff。二次认证完成后，配置了信任设备选项时会在同一 Cookie session 中执行 `saveFinger`，并把成功、上限、拒绝、无效响应和请求失败归类为脱敏状态；失败和未完成的二次认证都会保持在明确的可恢复状态或回滚；`SessionCoordinator` 负责将各服务的认证结果和 deadline 统一写入 `SessionRegistry`。
- `identity_execution` 的 identity 请求使用专用的逐跳重定向观察：同源 `301/302/303/307/308` 按当前 URL 解析并继续，跨源跳转交给显式 origin/path allowlist；每一跳只保留是否收到非空、非删除型 `Set-Cookie` 的布尔证据，Cookie 名称和值不会进入诊断。`VERITY_CODE` 成功 JSON 和合法的 `saveFinger` JSON 所产生的证据属于同一次 verified flow，并安全传给后续精确 allowlist 的 identity continuation/callback 判定，因此中间响应已经建立会话、最终 `200` 页面没有新 Cookie 或 service ticket 时不会误报缺少服务票据。最终页面仍必须通过来源、路由、登录表单、失败和 invalidation 检查；普通成功文案、任意 HTTP 200、空/删除 Cookie 和伪造 ticket 不能通过。该 identity Cookie proof 不冒充 Learn、INFO 或其他下游服务的 session proof；ticketless service handoff 仍要求目标服务自己的 CSRF 或当前响应 Cookie。
- `info` 和 `usereg` 保持自己的跳转、CSRF、验证码、设备和认证表单 profile；对应的 execution client 通过共享 Cookie transport 执行请求，并把 HTTP 200 登录页、失败页、未知 HTML、非 HTML 和非成功状态分开；INFO 返回的 WebVPN 长 URL 只作为 opaque value 保存。
- `session` 为每个 `ServiceId` 管理独立的 anonymous/authenticating/second-factor/authenticated/expired 状态，ticket 与 CSRF 在绑定时检查服务归属。session snapshot 只暴露凭据是否存在，不持久化凭据，也不实现 HTTP 或密码学。
- `tunet` / `tunet_client` 将 auth4/auth6、HTTPS、HTTP 方法、callback、`ac_id`、IP family、外层 digest 候选和两种状态响应形态建模。当前公开 Portal.js 的 token-keyed HMAC-MD5/srun_bx1 profile 已在 Rust 中实现；generic `OuterDigest` 路径仍只转发调用方提供的 wire value，旧客户端的其他摘要约定保持显式不支持，不自动回退。
- Flutter 概览桥接已经有 source-aware facade DTO、可选 `sectionErrors` 和 Rust-owned opaque `CampusRuntime`。Rust 负责日期/标识符的 wire string 化以及 live/cache/demo、ready/stale/error 状态映射；Flutter repository 只负责校验 envelope、转换视图模型并把分区错误交给对应卡片。应用启动显示登录页，登录和二次认证由 Flutter 调用稳定状态方法，Cookie、HTML、ticket、CSRF 和 live resolver 都留在 Rust。runtime 在 identity、Learn CSRF 和学期一致性 proof 完成后创建 Learn-only live source；只有组合概览和 Registrar 读取才继续要求 ALL_ZHJW 与 Registrar calendar proof。旧的 `load_overview` 和 `load_demo_overview*` 符号仍为兼容层保留，但生产构建中的 fixture source 会 fail closed；它们不能返回 demo overview，产品 runtime 必须使用 `CampusRuntime::load_overview`。
- `api::service_catalog` 通过 `list_service_catalog` 暴露默认目录，通过 opaque `CampusRuntime::service_catalog` 暴露同一 runtime 的实时粗粒度状态；两者都不含传输和 session 字段。Flutter `ServiceCatalogRepository` 只做字段归一化、隐藏基础设施条目和状态映射，不直接发起 HTTP。`requires_service_session` 表示统一认证已可复用但目标服务仍需要独立 handoff/session proof，`requires_independent_login` 表示网络自助或校园网有自己的登录边界，`not_configured` 表示该服务没有可用适配器或部署配置。图书馆的区域、座位和独立 Socket 状态读取已经有 Rust adapter 和 macOS action，但仍须先完成图书馆服务 handoff；校园卡继续按自己的 session proof 处理。目录 capability metadata 与具体数据 bridge 分开管理；成绩和 Registrar 本科考试 bridge 都只在相应 Registrar session proof 下广告，考试 Flutter action 不会把记录转成课表；边界见 [`docs/service-catalog.md`](service-catalog.md)。

这些模块目前以 profile、请求计划、受控请求执行和 parser 单元测试为主。统一认证登录页、公钥驱动的 SM2 wire password、URL-encoded/multipart 登录、带 ticket 或 Cookie-backed handoff 证明、可继续的二次认证和可选 `saveFinger` 信任设备编排，网络学堂 roaming、课程/公告/作业列表、教务课表、成绩读取和 TUNet 已经可以通过 Cookie-aware transport 执行各自的已验证请求边界；INFO 新闻、图书馆和校园卡分别保留自己的 response proof。图书馆区域、日期段、座位和 Socket 状态已经连接共享 transport、session 失效处理和 Flutter/macOS bridge，其中 Socket action 只接受独立顶层数组 parser 成功后的 DTO。Learn 公告当前只接入 Rust live source，详情附件、Inbox、文件、讨论、答疑和问卷仍未接入。`LearnSessionOrchestrator` 可以把 identity ticket roaming 后获得的 CSRF 证据推进到独立的学习 session，`RegistrarSessionOrchestrator` 可以在课表 JSONP proof 后推进独立的教务 session，`CampusRuntime` 可以把这些步骤组合为 Flutter 可调用的 opaque session。fixture 测试验证的是协议边界和失败分类，不等同于真实账户登录成功；TUNet 的公开 `srun_bx1` 摘要 fixture 也不等同于真实账户登录成功。

## 推荐 Rust 分层

第一阶段可以继续使用当前单 crate，模块边界先保持清晰，规模变大后再拆 workspace：

- `domain`：`ServiceId`、credential/session、ticket、CSRF、二次认证 challenge、`CourseRole`、`AcademicStage`、课程、日程、待办和状态模型。
- `transport`：独立 Cookie jar、只跟随同 scheme/host/port 的有限重定向、表单编码、JSON/JSONP/HTML 解码、字符集、超时、限速和重试。跨 origin 的跳转会停在原始 HTTP 响应，必须由对应服务的显式 allowlist handoff 处理。
- `identity`：统一认证、公钥/SM2、单设备登录、二次认证、信任设备和 logout。
- `learn`：学期、课程、文件、通知、作业、讨论、问卷和 CSRF。
- `registrar`：`ALL_ZHJW` ticket、28 天日历分块、本科/研究生路由、成绩 profile/parser，以及通过已有 Registrar session 执行的已验证本科考试页面；研究生、旧 JSONP 和未确认日期语义保持禁用。
- `info`：服务目录和 roaming URL 解析。
- `usereg`：网关验证码、设备和账户管理。
- `tunet`：auth4/auth6、profile 化摘要、登录/注销/状态和响应 decoder。
- `api`：只向 Flutter 暴露稳定 DTO、`Result` 和进度/二次认证事件。

Flutter bridge 的入口应类似 `identity_begin_login`、`learn_list_courses`、`registrar_list_calendar`、`info_get_calendar`、`tunet_login` 和 `tunet_status`。原始 Cookie、HTML、WebVPN URL、协议 DTO 不得进入 widget。

错误至少需要区分 transport、HTTP、HTML/JSON/JSONP 解码、认证过期、验证码、二次认证、错误凭据、路由变更、限速、角色不支持和协议 profile 不支持。

## 参考项目的许可边界

| 项目 | 许可判断 | Shuimuli 的使用方式 |
| --- | --- | --- |
| `BenderBlog/traintime_pda` / XDYou | MPL-2.0，部分文件需逐文件看 SPDX | 借鉴页面/repository/课表和跨端布局；不要复制品牌素材。直接复用 MPL 文件时保留文件级义务。 |
| `thu-info-community/thu-info-app` | 当前 monorepo 为 BSL 1.1 | 只读服务清单、协议和路由变化，自行重写；不直接引入源码、fixture 或素材。 |
| `Harry-Chen/thu-learn-lib` | MIT | 可参考网络学堂路由、Cookie/CSRF 和数据模型；直接移植代码时保留 MIT notice。 |
| `ZelinZhou-THU/thu-calendar-sync` | MIT | 参考近期认证、SM2、二次认证、`ALL_ZHJW`、28 天分块和 ICS 模型。 |
| `smartThise/NextTHUxk` | 未声明许可证 | 仅看产品和协议思路；不复制代码、评价数据库或品牌。 |
| `robertying/learnX`、`Learn-Helper` | MIT 文本带清华关联机构例外条款 | 只借鉴功能行为，默认不复制代码和资源。 |
| `Starrah/THUCourseHelper` | MIT，代码较旧 | 只参考旧产品结构和提醒设计，旧路由需重新验证。 |
| `Berrysoft/tunet-rust` | MIT | 可参考 Rust 分层和状态模型，保留 MIT notice，并重新验证摘要和 HTTP 选项。 |
| `z4yx/GoAuthing` | GPL-3.0 | 仅作为 TUNet wire-level 对照，不链接或复制实现。 |
| `thuservices/thuservices`、`thu-xiyi` | 未声明许可证或已 archived | 仅做地址和功能考古，不复制代码、接口或资源。 |
| `InfoTsinghuaRSS`、`courseweb` | GPL-3.0；后者还是台湾 NTHU | 只借鉴 parser/UI 信息组织，自行实现。 |

当前应避免把 archived 的 `thu-info-lib`、`thu-xiyi`、旧 THUCourseHelper 路由当作新 API，也不能把 GoAuthing 的 MD5 与 tunet-rust 的 HMAC-MD5 当作同一协议。所有直接复用的 MIT/MPL 内容都要在源码和 `NOTICE` 记录中保留出处。
