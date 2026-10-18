# Shuimuli 参考实现交叉审计（2026）

核验日期：2026-09-11（Asia/Singapore）

本文件记录当前 Shuimuli 工作区与六个公开参考仓库的静态交叉审计。审计只新增本文件，不修改业务源码、测试、配置或其他文档。外部仓库均在临时目录 `/tmp/shuimuli-reference-audit-20260911/` 中按默认分支浅克隆，并用固定 HEAD 复查；临时克隆不属于当前 Shuimuli 工作区。

## 证据规则

- **当前代码**：指各仓库在本次核验日期看到的默认分支 HEAD。路由和字段结论均应回到本文件列出的固定提交和文件路径复核。
- **旧归档**：指仓库已被 GitHub 标记为 archived，或仓库自己明确写明已经迁移/弃用的代码。旧归档可以帮助解释历史行为，不能替代当前实现证据。
- **未知许可证**：根许可证文件缺失、GitHub API 未识别，且 README 中的短语不足以证明完整代码授权时，标记为未知。README 单独写着 MIT 不被当作已经核实的完整代码许可证。
- 路由、请求参数、加密输入输出和 UI 行为来自公开源代码的静态阅读；它们不等于 2026-09-11 服务器仍然可用，也不等于 Shuimuli 已经完成真实账号登录。
- 本轮没有使用真实账号做 live login，没有把票据、Cookie、验证码、个人数据或仓库中的可能凭据写入 Shuimuli。fixture、单元测试、注释代码和历史文件只按各自证据等级描述。

## 当前 Shuimuli Rust 基线

当前工作区没有 Git commit，`git status --short --branch` 显示 `No commits yet on main`，因此下面的 Shuimuli 文件引用的是审计时的工作树快照。现有 Rust 边界包括：

- `rust/src/identity.rs`、`identity_client.rs`、`identity_execution.rs`、`identity_session.rs`：统一身份登录页、公钥/密码 wire value、anchor ticket、二次认证状态和 Cookie-aware 执行计划。
- `rust/src/learn.rs`、`learn_client.rs`、`learn_session.rs`、`learn_todos.rs`：学生/教师课程 profile、网络学堂漫游、CSRF、课程 JSON 和三个学生作业列表。
- `rust/src/registrar.rs`、`registrar_client.rs`、`registrar_session.rs`：`ALL_ZHJW` ticket、本科/研究生课表路由、28 天分块和 JSONP 解码。
- `rust/src/info.rs`、`info_client.rs`、`usereg.rs`、`usereg_client.rs`：按服务区分路径、字段和 WebVPN opaque redirect 的边界。
- `rust/src/tunet.rs`、`tunet_auth.rs`、`tunet_client.rs`：auth4/auth6 profile、当前 Portal.js `srun_bx1` 摘要、xencode/custom Base64/checksum，以及显式 digest profile 的拒绝策略。
- `docs/protocols.md` 已记录 identity multipart 登录和 `saveFinger` 信任设备编排的 Rust fixture；fixture 仍不等同于真实登录，TUNet fixture 也不等同于真实账号登录。

当前 Rust 已经形成了服务分层和部分受控请求边界，但下文的参考实现只能用来提出字段、路由、错误分类和交互验证建议，不能把参考仓库的实现状态直接转写为 Shuimuli 已完成。

## 统一身份、服务目录与跨服务行为：`thu-info-app`

### 来源、版本和许可证

- 仓库：[`thu-info-community/thu-info-app`](https://github.com/thu-info-community/thu-info-app)，默认分支 `master`，核验 HEAD [`1e24b5d808d7cee2a0b13ab2ad35acaba683b034`](https://github.com/thu-info-community/thu-info-app/tree/1e24b5d808d7cee2a0b13ab2ad35acaba683b034)，HEAD 日期为 2026-09-10。
- 近期重点文件：[`packages/thu-info-lib/src/constants/strings.ts`](https://github.com/thu-info-community/thu-info-app/blob/1e24b5d808d7cee2a0b13ab2ad35acaba683b034/packages/thu-info-lib/src/constants/strings.ts)、[`packages/thu-info-lib/src/lib/core.ts`](https://github.com/thu-info-community/thu-info-app/blob/1e24b5d808d7cee2a0b13ab2ad35acaba683b034/packages/thu-info-lib/src/lib/core.ts)、`schedule.ts`、`library.ts`、`cr.ts` 和 [`utils/network.ts`](https://github.com/thu-info-community/thu-info-app/blob/1e24b5d808d7cee2a0b13ab2ad35acaba683b034/packages/thu-info-lib/src/utils/network.ts)。HEAD 附近还包含 React monorepo 依赖更新和多个服务功能更新。
- [`LICENSE`](https://github.com/thu-info-community/thu-info-app/blob/1e24b5d808d7cee2a0b13ab2ad35acaba683b034/LICENSE) 的文本声明为 Business Source License 1.1，许可人是 `UNIDY2002`，Additional Use Grant 为 `None`，Change Date 为相应版本首次发布后四年，Change License 为 MIT。GitHub API 的许可证元数据显示为 `Other / NOASSERTION`，所以本审计以仓库 LICENSE 文本作为当前代码的主要许可证证据，并保留 API 未识别这一事实。

### 可复核的当前代码行为

- `core.ts`、`strings.ts` 和网络工具中可见统一身份登录页、公钥读取、SM2 密码 wire value（包含 `04` 前缀）、`/do/off/ui/auth/login/check`、`/b/doubleAuth/login`、`FIND_APPROACHES`、`SEND_CODE`、`VERITY_CODE`、`VERITY_TOTP_CODE` 以及 `/b/doubleAuth/personal/saveFinger` 相关编排。
- 服务目录包含成绩、课表、图书馆、校园卡、新闻、宿舍、电费、选课等多个服务的路径和字段；这适合用来检查 Shuimuli 是否把服务级 profile、字段名和错误分类混成了一个通用协议。
- 网络层包含 WebVPN OAuth/redirect、INFO 的 `onlineAppRedirect`，以及手工 Cookie 维护和有上限的 redirect 处理。它可以作为 redirect 不是普通 JSON 字段的行为参考。

### 可借鉴行为

- 建立按服务拆分的路由、字段和认证方式清单；同一身份系统下的 INFO、学习、教务、图书馆和校园卡请求不应默认共享一套响应结构。
- 保留二次认证的可继续状态，区分发送验证码、校验验证码、TOTP 和信任设备动作；在 redirect、Cookie 和登录失效之间保留明确的失败分类。
- 将 WebVPN/第三方跳转结果保存为带来源的 opaque value，并限制 redirect 深度，避免业务层手工拼接未知 URL。

### 不能复制的内容

- 当前代码属于 BSL 1.1；Additional Use Grant 为 `None`。本审计不把它当作可以直接复制到 Shuimuli 的 MIT 代码，也不复制其实现、fixture、Cookie、票据、品牌、图标、文案或可能带个人信息的样例。
- 不能把它的当前服务列表单独当作服务器当前可用性证明。每个 endpoint、字段和跳转仍需用脱敏 fixture 或获得授权的测试账号逐项验证。

### 与当前 Rust 实现的差异

- Shuimuli Rust 已有 identity、Learn、Registrar、INFO 和 USEREG 边界；`info_news`、`library_read` 和 `campus_card_read` 已分别形成独立的 profile/parser 基础，但还没有与该 monorepo 中 library、card、news、dorm、electricity、选课等服务一一对应的完整 transport/session/Flutter 业务模块。
- Rust 已经把 Cookie、HTML、CSRF、ticket 和 live resolver 留在 Rust；Flutter 只消费稳定 DTO/状态。这是可以保留的架构边界，但不能因此推断所有 `thu-info-app` 服务都已经接入。
- 当前 Shuimuli 已用自有 Rust fixture 覆盖 identity multipart 登录和 `saveFinger` trust-device 编排，但不能用参考仓库中存在相关函数来填补真实服务器验证状态。

### 下一步验证建议

- 当前脱敏 fixture 已覆盖公钥驱动的 SM2 `04` wire value、multipart 字段、二次认证分支和 `saveFinger` 成功/上限/拒绝/无效响应；下一步仍需用授权测试账号做一次端到端确认。
- 为 INFO、WebVPN、图书馆和校园卡分别记录 host、路径、字段和登录前置条件；不要因为它们都来自统一身份而合并 parser。
- 在确认需要复用任何代码前，逐文件核对 BSL 版本、变更日期和适用通知；当前实现优先按行为重写并保留来源记录。

## 网络学堂课程、公告与作业：`thu-learn-lib`

### 来源、版本和许可证

- 仓库：[`Harry-Chen/thu-learn-lib`](https://github.com/Harry-Chen/thu-learn-lib)，默认分支 `master`，核验 HEAD [`d74784aeb39ef05a9f8e77782ecb492cc0c011a5`](https://github.com/Harry-Chen/thu-learn-lib/tree/d74784aeb39ef05a9f8e77782ecb492cc0c011a5)，HEAD 日期为 2026-09-09。
- 近期提交涉及 co-teacher course、student list、discussion board、teacher semester route 和 homework detail；重点文件是 [`src/urls.ts`](https://github.com/Harry-Chen/thu-learn-lib/blob/d74784aeb39ef05a9f8e77782ecb492cc0c011a5/src/urls.ts)、[`src/cookie.ts`](https://github.com/Harry-Chen/thu-learn-lib/blob/d74784aeb39ef05a9f8e77782ecb492cc0c011a5/src/cookie.ts)、`src/index.ts` 和 `src/types.ts`。
- 根 [`LICENSE`](https://github.com/Harry-Chen/thu-learn-lib/blob/d74784aeb39ef05a9f8e77782ecb492cc0c011a5/LICENSE) 和 `package.json` 均声明 MIT。

### 可复核的当前代码行为和路由

- 身份路由包括 `/do/off/ui/auth/login/form/bb5df85216504820be7bba2b0ae1535b/0`、`/do/off/ui/auth/login/check` 和 `/do/off/ui/auth/login/checkSingle`。
- Learn 漫游使用 `/b/j_spring_security_thauth_roaming_entry?ticket=...`；学生课程使用 `/b/wlxt/kc/v_wlkc_xs_xkb_kcb_extend/student/loadCourseBySemesterId/{semester}/{lang}`。
- 学生公告使用 `/b/wlxt/kcgg/wlkc_ggb/student/pageListXsbyWgq` 和 `pageListXsbyYgq`；教师公告使用 `/b/wlxt/kcgg/wlkc_ggb/teacher/pageListbyWgq` 和 `pageListbyYgq`。四个 endpoint 都是 POST，课程 ID 通过 `aoData` JSON 数组提交，`_csrf` 通过 query 参数提交。
- 教师或 co-course 使用 `/b/kc/v_wlkc_kcb/queryAsorCoCourseList/{semester}/{coCourseIndex}`；学生作业使用 `/b/wlxt/kczy/zy/student/zyListWj`、`zyListYjwg` 和 `zyListYpg`。
- Registrar ticket 使用 `/b/wlxt/common/auth/gnt`，参数中包含 `appId=ALL_ZHJW`；教务侧登录使用 `/j_acegi_login.do?url=/&ticket=...`，课表路由使用 `/jxmh_out.do` 和 `m=bks_jxrl_all|yjs_jxrl_all` 及日期/JSONP 参数。
- `src/cookie.ts`、`src/index.ts` 的行为包括从学习平台 HTML 提取 CSRF，发现 `login_timeout` 或 HTTP 403 时重新登录，按学生/教师拆分课程路由，并把三个学生作业列表合并成统一作业模型。Node 环境维护 Cookie，浏览器环境使用 `credentials: include`。

### 可借鉴行为

- 以学生、教师和 co-course profile 区分路由，避免只用一个课程 URL 猜测返回结构。
- 将课程公告的 active/expired endpoint 与 INFO news 分开；公告成功响应必须有 `result: "success"` 以及 `object.aaData` 或 `object.resultsList` 数组，显式空数组才表示没有公告。
- 把 HTML 中的 CSRF 视为当前 session 的证据，并在登录超时、403、课程内容为空和作业 provider 失败之间保留不同错误语义。
- 将多个作业来源映射为统一 todo 模型，同时保留来源和 provider 错误，使 UI 可以显示部分成功而不是把失败误报为空列表。

### 不能复制的内容

- MIT 允许在保留许可和版权信息的前提下使用代码，但本审计不直接复制其 TypeScript Cookie 实现、测试票据、Cookie、课程资料、个人数据或品牌内容。
- 不能把仓库里的 URL 字符串当作服务器当前可用性的单独证明；路由需要结合响应结构和授权账号验证。

### 与当前 Rust 实现的差异

- 当前 Rust 已有学生/教师课程 profile、`/b` roaming、CSRF、课程 JSON、三个作业路由和 todo 映射，且由共享 Rust transport 持有 Cookie；新增的 `learn_announcements` adapter 通过四个公告 endpoint 读取 active/expired 列表，并由 `CampusLiveDataSource::list_learn_announcements()` 提供最小 live 入口。Flutter 不接触 CSRF、Cookie、HTML 或 URL。
- Rust 还没有完整覆盖该库的公告详情/附件、Inbox、文件、通知聚合、讨论、问卷、收藏、评论、提交作业等更广 API。不能把“近期提交存在”写成 Shuimuli 已实现；INFO news 也不能代替 Learn 公告。
- **关键冲突待核验**：该仓库当前代码使用 `/b/j_spring_security_thauth_roaming_entry`，而 `thu-calendar-sync` 当前代码使用 `/f/j_spring_security_thauth_roaming_entry`。两者不能在没有 response/redirect 证据时合并为一个已证实路由；当前 Shuimuli Rust 采用 `/b`，但这只说明当前实现选择，不说明 `/f` 一定错误。

### 下一步验证建议

- 对 `/b` 和 `/f` 分别保留请求、最终 URL、Cookie 变化、HTTP 状态、登录页标记和课程 HTML 的最小脱敏记录，确认它们是部署差异、历史差异还是不同入口。
- 对学生、教师、co-course、三个作业 provider 和公告 active/expired 两组 endpoint 继续维护 fixture；测试 CSRF 绑定 session、单 provider 失败、整组失败、登录超时和显式空数组的状态转换。当前公告列表边界已有脱敏 fixture，仍需在授权环境做一次线上响应确认。
- 如果扩展文件、讨论或作业提交，先定义 Rust DTO 和错误来源，再在 Rust transport 中实现；不要让 Flutter 直接复刻 TypeScript 的 Cookie/HTML 处理。

## 课表认证与 ICS：`thu-calendar-sync`

### 来源、版本和许可证

- 仓库：[`ZelinZhou-THU/thu-calendar-sync`](https://github.com/ZelinZhou-THU/thu-calendar-sync)，默认分支 `master`，核验 HEAD [`519b81c5fdc7ed1d1f6d6b86e0349b0c097ae744`](https://github.com/ZelinZhou-THU/thu-calendar-sync/tree/519b81c5fdc7ed1d1f6d6b86e0349b0c097ae744)，HEAD 日期为 2026-05-23。
- 重点文件：[`src/thu_calendar_sync/auth.py`](https://github.com/ZelinZhou-THU/thu-calendar-sync/blob/519b81c5fdc7ed1d1f6d6b86e0349b0c097ae744/src/thu_calendar_sync/auth.py)、`fetcher.py`、`ics_writer.py`、`models.py`、`tests/test_auth.py` 和 `tests/test_fetcher.py`。近期后续提交主要更新 README、许可证和 CLI 外观；认证/抓取核心仍应按源文件和固定 HEAD 复核。
- 根 [`LICENSE`](https://github.com/ZelinZhou-THU/thu-calendar-sync/blob/519b81c5fdc7ed1d1f6d6b86e0349b0c097ae744/LICENSE) 为 MIT。

### 可复核的当前代码行为和路由

- WebVPN bootstrap 当前把主登录解析为运行时生成的 `/do/off/ui/auth/login/form/<appId>/0` 与 `/do/off/ui/auth/login/check`；二次认证使用 `/b/doubleAuth/login` 和 `/b/doubleAuth/personal/saveFinger`，并涉及 `/do/off/ui/auth/login/redirect2Jsp`。动态页面只取一次并复用其 Cookie/SM2 公钥上下文，成功 handoff 仍需 ticket 或实际的 allowlisted Cookie-backed GET proof。
- 该仓库当前代码使用 `/f/j_spring_security_thauth_roaming_entry` 漫游到 Learn，然后从课程首页提取 `_csrf`。
- 它向 `/b/wlxt/common/auth/gnt` POST `appId=ALL_ZHJW`，再用 `/j_acegi_login.do?url=/&ticket=...` 登录教务；本科/研究生分别选择 `bks_jxrl_all` 或 `yjs_jxrl_all`。
- 课表查询使用 `/jxmh_out.do`，日期参数为 `p_start_date`、`p_end_date`，回调参数为 `jsoncallback`，实现按最多 28 天分块并生成 ICS；另有实验性的 Outlook 写入路径。
- `tests/test_auth.py` 覆盖 CSRF 提取、SM2 输出形状、`saveFinger` 字段以及成功/失败行为。这些测试证明测试样例下的编排，不证明真实服务当前接受相同请求。

### 可借鉴行为

- 先完成身份和漫游，再把 Learn 的 CSRF 绑定到 `ALL_ZHJW` ticket 交换，最后消费 Registrar 日历 JSONP；每一步都可以保存可审计的证据。
- 本科/研究生使用不同日历 method，日期窗口有上限，JSONP 用严格的裸文本/双引号和业务错误解析，避免把 HTML 登录页当成空课表。
- 把认证、抓取、模型和 ICS 写出分层；认证测试只验证字段和状态，不把真实账号写进 fixture。

### 不能复制的内容

- MIT 代码如果被选定复用需要保留许可证和版权信息；本审计不直接复制 Python 登录、Cookie、票据、个人课表、Outlook 写入或西式日历品牌素材。
- `/f` 路由只能作为该仓库当前代码的静态观察，不能在当前服务器未验证时覆盖 Shuimuli Rust 已采用的 `/b`，也不能单独证明哪一个入口长期有效。

### 与当前 Rust 实现的差异

- 当前 Rust 已有 `ALL_ZHJW`、本科/研究生日历 method、28 天分块、严格 ticket/JSONP 解码；这与该仓库的课表抓取行为相互印证。
- `docs/protocols.md` 已记录 Shuimuli 自有 fixture 对 identity multipart 登录和 `saveFinger` trust-device 编排的验证。因此，该仓库只能证明字段和流程值得测试，不能证明 Shuimuli 的统一身份链路在真实服务器上已经完成。
- 当前 Rust `learn.rs` 固定 `/b/j_spring_security_thauth_roaming_entry`，与本仓库的 `/f` 存在待解释差异；这项差异必须保留在实现和验证记录中。

### 下一步验证建议

- 用同一授权测试账号在隔离环境比较 `/b`、`/f` 的最终 URL、Cookie、课程首页和 `_csrf`，并把部署/账户类型作为变量记录。
- Shuimuli 已用 mock/fixture 验证 multipart 登录、二次认证、`saveFinger` 的字段和失败状态；只有在授权环境验证真实响应后，才决定是否把 trust-device 作为可选能力暴露给 UI。
- 用本科和研究生两种 profile 验证 28 天边界、JSONP callback 名、空结果、过期 ticket 和 HTML 登录页误响应。

## TUNet：`Berrysoft/tunet-rust`

### 来源、版本和许可证

- 仓库：[`Berrysoft/tunet-rust`](https://github.com/Berrysoft/tunet-rust)，默认分支 `master`，核验 HEAD [`9727f20667c4a54ff8d93a766f3b14b0fa73971a`](https://github.com/Berrysoft/tunet-rust/tree/9727f20667c4a54ff8d93a766f3b14b0fa73971a)，HEAD 日期为 2026-08-11。
- 重点文件：[`tunet-helper/src/auth.rs`](https://github.com/Berrysoft/tunet-rust/blob/9727f20667c4a54ff8d93a766f3b14b0fa73971a/tunet-helper/src/auth.rs)、[`authtea/src/lib.rs`](https://github.com/Berrysoft/tunet-rust/blob/9727f20667c4a54ff8d93a766f3b14b0fa73971a/authtea/src/lib.rs)、`tunet-helper/src/lib.rs` 和 `Cargo.toml`。
- 根 [`LICENSE`](https://github.com/Berrysoft/tunet-rust/blob/9727f20667c4a54ff8d93a766f3b14b0fa73971a/LICENSE) 为 MIT。

### 可复核的当前代码行为和路由

- 非 Android profile 使用 `https://auth4.tsinghua.edu.cn/cgi-bin/get_challenge`、`srun_portal`、`rad_user_info`，以及对应的 auth6 host；Android 常量使用 HTTP。
- challenge 参数包含 `username`、`double_stack=1`、`ip` 和 `callback`。登录 POST 包含 `action=login`、`ac_id`、`double_stack`、`n=200`、`type=1`、`username`、`password`、`info`、`chksum` 和 `callback`；status 使用 `rad_user_info`，logout 使用 `srun_portal` POST。
- 在 HEAD 可见的 `tunet-helper/src/auth.rs` 中，摘要代码使用 `Hmac::<Md5>::new_from_slice(&[])`，再把 token 作为 message；`info` 使用 `AuthTea::new(token.as_bytes())`，`chksum` 使用以 token 分隔的 SHA-1。该段代码的 blame 日期为 2025-11-04，不能因为仓库 HEAD 更晚就把算法当作新近验证。

### 可借鉴行为

- auth4/auth6、平台差异、challenge/login/status/logout 路由可以用来完善 Rust 的 profile 和状态机。
- `tunet-helper` 的后台 service/keep-online 分层可作为持续在线、状态刷新和前台 UI 解耦的架构参考。
- status 的 JSONP/逗号字段解码、网络错误和认证错误分离，适合转化为 Rust transport 的可测试边界。

### 不能复制的内容

- 虽然仓库声明 MIT，本审计仍不直接复制 `authtea`、品牌素材、账号/网络样例或其摘要实现。
- **不能把它的 HMAC-MD5 片段直接移植或作为回退算法。** 当前 Shuimuli 已独立核对的公开 Portal.js profile 是 HMAC-MD5（key 为 challenge token，message 为明文密码）；Berrysoft 这段代码是空 key、token 作为 message。两者不是同一个算法，出现相同的 HMAC-MD5 名称不足以证明互换兼容。

### 与当前 Rust 实现的差异

- `rust/src/tunet.rs` 已建模 auth4/auth6、IP、method、callback、`ac_id` 和摘要 profile；`rust/src/tunet_auth.rs` 独立实现当前 Portal.js `srun_bx1` 的 token-keyed HMAC-MD5、xencode、custom Base64 和 checksum。
- `rust/src/tunet_client.rs` 只允许显式 `CandidateHmacMd5Hex` 进入 Rust-owned 计算；其他候选返回 `UnsupportedSrunDigest`。generic `OuterDigest` 只转发调用方已经提供的 wire value，不用 Berrysoft 的代码猜测摘要。
- 当前 Rust 的 fixture 只证明摘要和请求边界；它没有证明 auth4/auth6 服务器、当前校园网、Android HTTP 或真实账号登录一定成功。

### 下一步验证建议

- 以公开 Portal.js 当前版本和浏览器开发者工具记录为主，生成 challenge、密码摘要、`info`、`chksum` 的脱敏 golden vectors；分别验证 auth4/auth6 和平台协议。
- 对 status 的 JSONP、逗号分隔字段、登录失败、已在线、IP 变化和 logout 做 fixture；保持不匹配 digest profile 时显式失败，不做静默回退。
- 只有在授权测试环境确认网络返回值后，才验证 keep-online 的周期、退网和重新登录行为。

## UI、状态和跨端组织：`BenderBlog/traintime_pda`

### 来源、版本和许可证

- 仓库：[`BenderBlog/traintime_pda`](https://github.com/BenderBlog/traintime_pda)，默认分支 `main`，核验 HEAD [`c40c4e226784a09b497dfce1e10fb9534dfc821d`](https://github.com/BenderBlog/traintime_pda/tree/c40c4e226784a09b497dfce1e10fb9534dfc821d)，HEAD 日期为 2026-09-08；近期发布提交为 v1.6.6。
- 重点目录：`lib/page/classtable`、`lib/repository`、`lib/page/library`、`lib/page/public_widget`、`ios/ClasstableWidget`。抽查文件包括 [`lib/repository/network_client.dart`](https://github.com/BenderBlog/traintime_pda/blob/c40c4e226784a09b497dfce1e10fb9534dfc821d/lib/repository/network_client.dart)、`lib/page/classtable/classtable.dart`、`lib/page/public_widget/public_widget.dart` 和 `ios/ClasstableWidget/ClasstableWidget.swift`。
- 根 [`LICENSE`](https://github.com/BenderBlog/traintime_pda/blob/c40c4e226784a09b497dfce1e10fb9534dfc821d/LICENSE) 为 MPL-2.0；抽查文件头还出现 `MPL-2.0`、`MPL-2.0 OR Apache-2.0` 和 `MPL-2.0 OR MIT` 等逐文件 SPDX 表达式。

### 可借鉴行为

- 课表按周、日和大节拆分，提供 current-time indicator；repository/session 分层使网络状态和页面状态可以分别测试。
- `NetworkClients` 按协议维护不同 Dio 和 CookieJar；公共 widget 使用响应式阈值、最大内容宽度、列表/卡片、错误重试和 fail-soft 组件。
- iOS Widget 的同步思路、UI/状态/repository 的目录组织，可帮助 Shuimuli 设计跨端展示和缓存边界。

### 不能复制的内容

- 该仓库的协议和数据层属于西电/XDU，源代码中可见 `ids.xidian.edu.cn`、`ehall.xidian.edu.cn`、`yjspt.xidian.edu.cn`、`mfindxidian.libsp.cn` 和 `zfw.xidian.edu.cn`。不能把它们的 endpoint、登录协议、Cookie 语义或字段当作北京清华 THU 协议。
- 不能直接复制 XDU 品牌、图标、素材或用户数据。
- 如果复用任何代码，必须按每个文件的 SPDX 表达式处理 MPL-2.0 的文件义务、适用的 Apache/MIT 选项、版权和 NOTICE 信息；本审计不把“仓库有多个 SPDX 选项”简化成整仓库 MIT。

### 与当前 Rust 实现的差异

- 该项目把 HTTP、Cookie、HTML 和服务 repository 放在 Dart；Shuimuli 的设计把网络、协议、Cookie、HTML 解析和 DTO 放在 Rust，Flutter 只负责 UI 和状态展示。
- 因此可借鉴的是周视图、当前时间指示器、错误重试、widget 数据同步和状态组织；不借鉴其数据层实现，也不把它作为 THU 路由证据。

### 下一步验证建议

- 先用 Shuimuli 自己的 DTO/缓存 fixture 验证周/日/大节切换、跨午夜、无课表、部分服务失败和重试状态，再决定是否吸收交互布局。
- 对 Widget/后台刷新定义 Rust-owned snapshot 和过期状态，避免 Flutter 或原项目的 Dart repository 直接持有 THU Cookie。
- 复用代码前逐文件执行 SPDX 和 NOTICE 检查，并保存变更文件清单。

## 选课产品与教务路由：`NextTHUxk`

### 来源、版本和许可证

- 仓库：[`smartThise/NextTHUxk`](https://github.com/smartThise/NextTHUxk)，默认分支 `main`，核验 HEAD [`9c8488a888601cb2f48c1f5d26fc9129b0d607e4`](https://github.com/smartThise/NextTHUxk/tree/9c8488a888601cb2f48c1f5d26fc9129b0d607e4)，HEAD 日期为 2026-09-10；最近提交是“官方教评特性冻结——相关代码全部注释保留”。
- 重点文件：[`src/data.js`](https://github.com/smartThise/NextTHUxk/blob/9c8488a888601cb2f48c1f5d26fc9129b0d607e4/src/data.js)、README 和 `docs`。`src/data.js` 同时包含当前可执行逻辑和大量历史注释代码，二者必须分开读。
- 根目录没有 `LICENSE` 文件，GitHub API 的 `license` 字段为 `null`。README 尾部写有 `License / MIT`，但在缺少根许可证文件且 API 未识别的情况下，**代码许可证仍标记为未知/未核实**。
- README 另声明 THU 选课社区评价数据为 CC BY-NC 4.0，并要求保留来源和作者信息。这个数据许可与代码许可分开处理，不能用 README 的 MIT 短语覆盖数据限制。

### 可复核的当前代码行为和路由

- 当前教务 host 包括 `zhjwxk.cic.tsinghua.edu.cn`、`zhjw.cic.tsinghua.edu.cn` 和 `webvpn.tsinghua.edu.cn`；培养方案为 `/jhBks.vjhBksPyfakcbBs.do`，课程目录为 `/xkBks.vxkBksJxjhBs.do?m=kkxxSearch&p_xnxq=...`。
- 志愿数据使用 `/xkBks.xkBksZytjb.do?m=tbzySearchBR...` 和 `m=tbzySearchTy...`；选课表单为 `/xkBks.vxkBksXkbBs.do`；已选课查询含 `m=yxSearchTab`。
- 候补相关 method 包括 `m=dlSearch`、`m=dlSearchTab`、`m=saveBksKcDl`、`m=selectBksDlCount`；退选/志愿调整包括 `m=deleteYxk`、`m=dlDelete`、`m=changeZY`；课余量包括 `m=xkqkSearch`、`m=kylSearch`；课程详情包括 `/js.vjsKcbBs.do?m=showToXs`。
- 当前代码路径显示 GBK 参数编码，POST 前 GET 页面取得一次性 `token`，选课后再次查询已选课/候补确认结果；还包含 WebVPN 前缀识别、session 失效和死页分类、草稿、冲突检测、课表预览以及 fail-soft 评价加载。
- `src/data.js` 中被注释的教评实现只能记录为历史归档/保留代码，不能当作当前可执行教评路由。

### 可借鉴行为

- 选课目录按需搜索和分页；提交前做冲突检查；提交后重新查询状态确认成功、候补或失败，而不是只相信 POST 返回。
- 对 GBK 参数、一次性 token、WebVPN 前缀、session 失效和死页做显式分类；评价加载失败不应阻塞课程搜索和课表预览。
- 草稿和队列/候补状态可以作为未来选课服务的 DTO 与 UI 状态参考。

### 不能复制的内容

- 代码许可证未知/未核实，不直接复制其代码、浏览器 Cookie/fetch 逻辑、品牌、图标或课程评价数据库。
- README 标为 CC BY-NC 4.0 的评价数据不能按普通 MIT 代码处理；若未来需要显示或迁移，必须另行确认来源、作者署名和非商业条件。
- 不能把注释保留的旧教评代码、README 的许可证短语或静态路由列表写成当前服务器已验证行为。

### 与当前 Rust 实现的差异

- 当前 Rust 具有 Registrar 课表 JSONP、`ALL_ZHJW` 和本科/研究生 calendar profile，但没有该项目的选课目录、培养方案、选课提交、候补、课余量、GBK 教务表单或结果确认服务。
- Flutter 不能直接复刻这个浏览器扩展的 fetch、Cookie、HTML、GBK 和一次性 token 处理；如果实现选课，应把它们改写为 Rust service/profile/DTO，并把提交后的重新查询做成协议要求。

### 下一步验证建议

- 在单独的授权测试环境先验证 GBK 参数、一次性 token 生命周期、WebVPN 前缀和死页识别；只读查询与写操作分开，写操作必须保留响应和二次查询证据。
- 建立选课、退选、候补、志愿调整的 mock 状态机，覆盖重复提交、课余量变化、session 失效和 POST 成功但状态未改变。
- 在任何数据接入前单独核对代码许可证和 CC BY-NC 评价数据的授权边界；在本审计完成前不把该仓库代码纳入 Shuimuli。

## 旧归档、未知许可证和本轮未深度核验项目

### `thu-info-community/thu-info-lib`：旧归档 MIT

- GitHub 已标记 [`thu-info-lib`](https://github.com/thu-info-community/thu-info-lib) 为 archived，默认分支 `main`，核验到的 HEAD 为 [`622d54caf750c90670af8f6a242dcde39667da`](https://github.com/thu-info-community/thu-info-lib/tree/622d54caf750c90670af8f6a242dcde39667da)，最后代码提交日期为 2023-09-24。
- README 含有 `DEPRECATION NOTICE: thu-info-lib has been migrated to thu-info monorepo`；根 LICENSE 为 MIT。
- 该仓库只能作为历史 API 和迁移背景。当前服务行为应以 `thu-info-app/packages/thu-info-lib` 为准，而当前 monorepo 的根 LICENSE 是 BSL 1.1；不能把旧归档 MIT 推广到当前 monorepo。

### 本轮未深度核验的参考表条目

参考表中的 `learnX`、`THUCourseHelper`、`InfoTsinghuaRSS`、`thu-xiyi`、`Learn-Helper`、`learn2018-autodown`、`thulearn2018` 和 `courseweb` 本轮没有做与上述六仓库同等深度的分支、近期文件、路由和许可证审计。因此本文件不复述它们的协议或许可证为已确认事实。`z4yx/GoAuthing` 和 `thuservices/thuservices` 只做过元数据/许可证状态层面的核对，没有形成协议结论；这些项目不进入下文的实现依据。

## 交叉结论

1. **Learn 漫游存在 `/b` 与 `/f` 的真实证据差异。** `thu-learn-lib` 当前 HEAD 记录 `/b/j_spring_security_thauth_roaming_entry`，`thu-calendar-sync` 当前 HEAD 记录 `/f/j_spring_security_thauth_roaming_entry`。当前 Shuimuli Rust 采用 `/b`；这三者不能在没有脱敏响应证据时被压成一个确定事实。
2. **Learn 公告与 INFO 新闻是两条协议。** `thu-learn-lib` 固定提交确认了学生/教师 active/expired 四个公告 endpoint、POST `aoData`、CSRF query 和 `result: "success"` + `object.aaData`/`resultsList` envelope；Shuimuli 已接入 Rust 列表 adapter，并由脱敏 fixture 覆盖请求边界与失败分类，但没有把公告详情、Inbox 或 INFO 数据混入该能力。
3. **TUNet 的 HMAC-MD5 不能按名称合并。** Berrysoft 当前代码片段是空 key、token 作 message；Shuimuli 当前 Portal.js profile 是 token 作 key、明文密码作 message。摘要、`info` 和 `chksum` 必须用固定向量分别验证，不能静默回退。
4. **许可证必须按仓库和文件边界处理。** `thu-info-app` 当前代码根 LICENSE 是 BSL 1.1；`thu-info-lib` 是已归档 MIT；`thu-learn-lib`、`thu-calendar-sync` 和 `tunet-rust` 根 LICENSE 是 MIT；`traintime_pda` 是 MPL-2.0 且有逐文件 SPDX 变体；NextTHUxk 的代码许可证未知/未核实，评价数据另标 CC BY-NC 4.0。
5. **XDU 项目适合做 UI/状态参考，不适合做 THU 协议证据。** `traintime_pda` 的 endpoint、登录、Cookie 和数据字段属于西电；Shuimuli 应只吸收交互和分层想法，并在 Rust-owned transport 下重写。
6. **NextTHUxk 的当前路由和注释代码必须拆开。** 当前可执行的 GBK、token、选课/候补结果确认行为可作为未来验证清单；注释保留的旧教评代码和 README 单独的 MIT 文字不能写成当前实现或已核实代码许可。
7. **静态交叉审计没有完成 live proof。** 当前文件、测试和 fixture 支持的是可复核的源代码行为和 Rust 边界；服务器当前可用、统一身份二次认证、`saveFinger`、`/b`/`/f` 入口、TUNet 登录和选课写操作都仍需授权环境验证。

## 下一步验证建议

按风险和依赖关系，建议依次完成：

1. 用授权测试账号确认 identity multipart、SM2 wire value、二次认证、`saveFinger` 和 anchor ticket 的真实 response 形状；当前 mock/fixture 已覆盖主要成功、上限、拒绝和无效路径。
2. 单独比较 Learn `/b` 与 `/f` 漫游入口，记录最终 URL、Cookie、课程 HTML、CSRF 和登录失效标记；未取得这些证据前保持两个候选，不改变当前 Rust 的明确失败边界。
3. 用本科/研究生 fixture 和授权测试账号验证 `ALL_ZHJW`、`j_acegi_login.do`、`jxmh_out.do`、JSONP、28 天边界和过期 ticket。
4. 用公开 Portal.js/浏览器捕获的脱敏 golden vector 核对 TUNet challenge、HMAC、xencode、custom Base64、checksum、status 和 logout；digest profile 不匹配时继续显式失败。
5. 若实现选课，先做只读目录和 mock 状态机，再验证 GBK、一次性 token、写操作后的二次查询和候补状态；将其作为独立 Registrar/XK service，不塞入现有日历 parser。
6. 每次考虑引用外部代码、素材或数据时，先按固定 commit 记录许可证、逐文件 SPDX、版权/NOTICE 和数据来源，再决定是否重写或取得授权。

## 公开来源与检查命令

### 固定公开来源

本轮使用的公开来源是 GitHub 仓库页面、固定 commit/tree/blob 页面、各仓库根 LICENSE/README、源代码和测试文件，以及 GitHub REST API 的 repository metadata/license 字段。固定快照入口如下：

- [`thu-info-app@1e24b5d`](https://github.com/thu-info-community/thu-info-app/tree/1e24b5d808d7cee2a0b13ab2ad35acaba683b034)；API：[`/repos/thu-info-community/thu-info-app`](https://api.github.com/repos/thu-info-community/thu-info-app)。
- [`thu-learn-lib@d74784a`](https://github.com/Harry-Chen/thu-learn-lib/tree/d74784aeb39ef05a9f8e77782ecb492cc0c011a5)；API：[`/repos/Harry-Chen/thu-learn-lib`](https://api.github.com/repos/Harry-Chen/thu-learn-lib)。
- [`thu-calendar-sync@519b81c`](https://github.com/ZelinZhou-THU/thu-calendar-sync/tree/519b81c5fdc7ed1d1f6d6b86e0349b0c097ae744)；API：[`/repos/ZelinZhou-THU/thu-calendar-sync`](https://api.github.com/repos/ZelinZhou-THU/thu-calendar-sync)。
- [`tunet-rust@9727f20`](https://github.com/Berrysoft/tunet-rust/tree/9727f20667c4a54ff8d93a766f3b14b0fa73971a)；API：[`/repos/Berrysoft/tunet-rust`](https://api.github.com/repos/Berrysoft/tunet-rust)。
- [`traintime_pda@c40c4e2`](https://github.com/BenderBlog/traintime_pda/tree/c40c4e226784a09b497dfce1e10fb9534dfc821d)；API：[`/repos/BenderBlog/traintime_pda`](https://api.github.com/repos/BenderBlog/traintime_pda)。
- [`NextTHUxk@9c8488a`](https://github.com/smartThise/NextTHUxk/tree/9c8488a888601cb2f48c1f5d26fc9129b0d607e4)；API：[`/repos/smartThise/NextTHUxk`](https://api.github.com/repos/smartThise/NextTHUxk)。
- 旧归档 [`thu-info-lib@622d54c`](https://github.com/thu-info-community/thu-info-lib/tree/622d54caf750c90670af8f6a242dcde39667da)；API：[`/repos/thu-info-community/thu-info-lib`](https://api.github.com/repos/thu-info-community/thu-info-lib)。

### 本轮执行的主要检查命令

以下是本轮用于复核工作区和外部快照的主要命令；其中仓库 URL、分支和路径按上面的固定来源替换：

    git status --short --branch
    git log -1 --format="%H%n%ad%n%s" --date=iso-strict
    git show HEAD:LICENSE
    git blame -L <start>,<end> -- <path>
    rg -n "route|endpoint|login|ticket|csrf|saveFinger|Hmac|License|SPDX" <repo>
    nl -ba <path> | sed -n '<start>,<end>p'
    curl -fsSL https://api.github.com/repos/<owner>/<repo>
    git clone --depth 1 --branch <branch> <repo-url> /tmp/shuimuli-reference-audit-20260911/<repo>

最终文件安全检查使用：

    test -e docs/reference-audit-2026.md
    wc -l docs/reference-audit-2026.md
    rg -n "未知|待验证|当前|归档|许可证|来源|核验" docs/reference-audit-2026.md
    git status --short
    git diff --stat

`git diff` 默认不会显示未跟踪的新文件，因此新文件的存在和内容长度还要结合 `test`、`wc`、`rg` 和 `git status` 判断。
