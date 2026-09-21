# 教务考试查询只读切片

本切片只处理教务系统的考试安排页面。它把考试查询和课表、成绩、按课程 JSONP 三类响应分开建模，并且只启用有独立公开证据的本科页面入口。

## 结论和能力边界

目前可验证的本科请求是：

```text
GET /jxmh.do?url=%2Fjxmh.do&m=bks_ksSearch
```

请求使用现有 Registrar Cookie 会话，不带请求体。`url` 的语义值是 `/jxmh.do`，但线上的原始 query 必须保留为 `url=%2Fjxmh.do&m=bks_ksSearch`，包括参数顺序和斜杠的 percent encoding。响应必须是同一 Registrar origin 下的 `200 text/html` 页面，`charset` 参数可以存在。

实现入口是 `RegistrarVerifiedExamPageProfile::undergraduate()`；旧的 `RegistrarExamPageProfile` 和 `RegistrarClient::fetch_exam_page()` 现在作为兼容别名复用同一已验证本科页面契约，因此不会再在有证据的路径上返回 `NotConfigured`。按课程 JSONP API 和旧的自由格式日期解析仍然明确返回未配置错误，因为它们没有同等强度的响应证据。研究生入口没有独立的同强度证据，明确返回 `UnsupportedGraduateRoute`。

## 会话和请求证明

考试 GET 复用已经完成 Registrar 登录的同一个 `CampusHttpTransport`。现有客户端完成 Learn 的 `ALL_ZHJW` ticket 交换后，通过教务登录路径建立 Registrar 会话；考试页面随后由同一 Cookie jar 发出。考试模块本身不接收账号、密码、ticket、Cookie、CSRF 或验证码，也不创建第二个会话。

本地 TCP contract fixture 先让 Registrar 登录响应发出一个仅用于测试的会话 Cookie，再调用考试页面。fixture 捕获并断言：

- 登录步骤是 GET 教务 ticket 登录路径，并保留 ticket 作为请求参数；
- 后续请求是考试页面的精确 GET 行；
- 后续请求带有登录响应建立的同一会话 Cookie；
- 考试 GET 没有 request body。

fixture 中的值都是本地合成值，不是账号、真实 Cookie、真实 ticket 或验证码。文档和实现不保存任何真实认证材料。

## 响应契约

页面必须包含一个首行完全匹配的九列表头，顺序固定为：

| 列序 | 表头 | 读取内容 |
| ---: | --- | --- |
| 1 | 开课系 | 可选系别 |
| 2 | 课程号 | 八位 ASCII 数字 |
| 3 | 课序号 | 一至三位 ASCII 数字 |
| 4 | 课程名 | 非空课程名 |
| 5 | 课程分类 | 可选分类 |
| 6 | 教师 | 可选教师 |
| 7 | 人数 | 空值、短横线或非空无符号十进制 |
| 8 | 考试日期 | 月.日、星期和上午/下午/晚上 |
| 9 | 考场 | 非空考场 |

当前解析器支持公开实现中看到的日期形式，例如 `06.22一 下午`、`06.22 一 下午` 和带 `星期`/`周` 前缀的形式，并验证月份和日期是合法日历值。数据行必须正好有九个单元格；缺失字段、错误课程号、错误序号、非法日期、非法人数或额外列都会失败。

确认过九列表头但没有数据行时，结果才是合法空列表。空正文、缺表、登录页、超时页、错误页、业务失败文本或不完整表格都不会被转成空列表。当前识别的业务失败包括“查询失败”“系统错误”“系统异常”“无权访问”“没有权限”和 `service unavailable`。

响应校验还要求：

- final URL 与配置的 Registrar origin 完全同源，不接受 userinfo、跨 origin、fragment 或异常端口；
- path 仍为 `/jxmh.do`；
- raw query 仍为 `url=%2Fjxmh.do&m=bks_ksSearch`，不能只比较解码后的键值；
- HTTP 状态严格为 `200`；
- Content-Type 的主类型严格为 `text/html`；
- 统一认证、教务登录、超时和登录表单响应被分类为认证失败；
- 日历接口、成绩表和未经确认的 JSONP payload 永远不会被映射成考试记录。

## 公开实现和负例证据

以下来源已在本轮搜索中固定到 commit，并已停止继续等待外部网络。代码按行为独立重写，没有复制外部实现、fixture 或认证材料。

1. [`fnoi16wjhui/Learning-Assistant@21795a4574ca98277a673c38e8887848a99f5b3a`](https://github.com/fnoi16wjhui/Learning-Assistant/commit/21795a4574ca98277a673c38e8887848a99f5b3a)（2026-06-20，MIT）直接使用 `GET https://zhjw.cic.tsinghua.edu.cn/jxmh.do?url=/jxmh.do&m=bks_ksSearch`，并按九个表头读取开课系、课程号、课序号、课程名、课程分类、教师、人数、考试日期和考场。这是当前实现中本科页面 method、path、query 及列顺序的主要公开证据。

2. [`Starrah/THUCourseHelper@64a543518f9007e2b5a615582bd049acf5d2ada9`](https://github.com/Starrah/THUCourseHelper/commit/64a543518f9007e2b5a615582bd049acf5d2ada9)（2020-09-16，MIT）保留了按课程请求 `/jxmh.do?m=bks_ksSearch&kch=...&kxh=...&p_xnxq=...&jsoncallback=...` 的旧 JSONP 形状。它与整页九列表格不是同一个响应契约，因此作为交叉负例记录，按课程 JSONP 在本切片中继续禁用。

3. [`Yifeeeeei/Monkey@df22c5f709fb873e412c038385c44653cc57d5ce`](https://github.com/Yifeeeeei/Monkey/commit/df22c5f709fb873e412c038385c44653cc57d5ce)（2024-05-15）在用户脚本中直接匹配 `http://zhjw.cic.tsinghua.edu.cn/...m=bks_ksSearch` 和 WebVPN 对应入口，并从 `biaodan_table` 的固定列读取课程名、考试日期和考场。它独立印证了页面型查询和固定表格列的方向，但没有被当作当前服务器的 live proof。

4. [`thu-info-community/thu-info-app@1e24b5d808d7cee2a0b13ab2ad35acaba683b034`](https://github.com/thu-info-community/thu-info-app/tree/1e24b5d808d7cee2a0b13ab2ad35acaba683b034)（2026-09-10 附近；当前仓库根许可证为 BSL 1.1）是近期公开实现的当前性参照。它继续把课表/日程放在 `/jxmh_out.do` 的日历接口中；本轮没有从它得到可替代独立考试页面的稳定响应契约。因此它提供了重要的负例边界：不能把日历事件标题包含“考试”就当作考试查询结果。

本地 [`docs/reference-audit-2026.md`](reference-audit-2026.md)、[`docs/registrar-academic.md`](registrar-academic.md)、`rust/src/registrar.rs`、`rust/src/registrar_client.rs` 和 `rust/src/registrar_exam.rs` 共同确认：教务登录和 Cookie 会话应由现有 Registrar transport 持有；课表 `/jxmh_out.do`、成绩 `/cj.cjCjbAll.do` 和考试页面必须有各自的 response contract。当前仓库没有把课表或成绩 parser 复用到考试切片。

## 匿名部署探测和证据强度

在不携带账号、密码、Cookie、ticket 或验证码的前提下，对下面的公开地址做过一次路由探测：

```text
https://zhjw.cic.tsinghua.edu.cn/jxmh.do?url=%2Fjxmh.do&m=bks_ksSearch
```

当时观察到 `302 -> timeout.jsp`，最终为 HTTP `200`，Content-Type 为 `text/html;charset=gbk`。这证明当前部署仍识别该路由，并且匿名访问会遇到 Registrar 会话门槛；它不证明匿名请求可以得到考试数据，也不证明登录后表格列或空结果在当前账号下已经成功返回。

因此本切片的证据强度是：公开代码的固定 commit 交叉验证，加上当前部署的匿名路由/会话门槛验证，再加上本地 TCP 会话和响应 contract fixture。仍缺少一个授权测试账号在当前部署完成 `ALL_ZHJW`、Registrar ticket 登录并返回真实九列表格或确认过的 header-only 页面这一项 authenticated live proof。没有这项证明，不能把当前实现描述成已完成真实账号端到端验证。

## 改动和测试边界

本切片只涉及：

- `rust/src/registrar_exam.rs`：独立本科页面 profile、严格 URL/响应/HTML 校验，兼容旧公开入口，以及明确的研究生、日历 fallback 和旧 JSONP 失败边界；
- `rust/src/registrar_client.rs`：让公开的 `fetch_exam_page()` 入口执行已验证本科页面，并继续让按课程 JSONP 入口 fail closed；
- `rust/src/campus_live.rs`：让 runtime 复用已认证 Registrar client 的 Cookie-aware transport 读取该页面，不把考试页并入课表数据源；
- `rust/src/api/runtime.rs`：实现 `CampusRuntime::load_exams(start_date, end_date)`，只接受两个空日期参数，并将九列表格映射为严格考试 DTO；
- `rust/src/service_catalog.rs` 和 `rust/src/api/service_catalog.rs`：在 Registrar session proof 下广告 `read_exams`，并绑定独立的 `registrar_exam_session` proof/`exams` action route；
- `rust/tests/registrar_exam_contract.rs`：请求 method/query/body/encoding、origin/path/status/content/login/business failure、九列表格、合法空结果、课表/成绩误判保护和同一 Cookie 会话的本地 TCP fixture；
- `rust/tests/registrar_contract.rs`：通过共享 ticket/login Cookie fixture 验证旧 `fetch_exam_page()` 兼容入口；
- `rust/src/api/runtime.rs` 的本地 TCP runtime fixture：验证 runtime 只发出精确考试页 GET，并返回严格 DTO；日期参数和研究生 runtime 入口均 fail closed；
- Flutter bridge、service catalog、action route 和 macOS dialog：只传递考试页字段，不把月日/session 拼成带年份或开始/结束时间的日历事件；
- `docs/registrar-exam-read.md`：本证据和能力边界记录。

没有修改 Learn todo、identity 或 library socket 切片，也没有写入任何真实账号、Cookie、ticket、CSRF 或验证码。

### Runtime 和 bridge 语义

`CampusRuntime::load_exams(start_date, end_date)` 保留了早期 bridge 的两个参数，
但当前已验证页面没有日期 query，也没有经交叉验证的服务端日期筛选语义。因此只有
`start_date == ""` 且 `end_date == ""` 时才会执行请求；任何非空值，包括看似合法的
`YYYY-MM-DD`，都会在发请求前返回明确错误。runtime 不会用月日猜年份，也不会在本地
把完整页面过滤成一个伪造的日期窗口。

返回的 `CampusExamReportDto` 只有 `stage`、`exam_count` 和考试行；每行保留课程号、
课序号、课程名、月、日、星期、上午/下午/晚上、页面原始安排、考场、系别、课程分类、
教师和人数。没有 `starts_at`、`ends_at`、`window_start`、`window_end` 或 JSONP
callback 字段，所以 Flutter 不可能把这组记录误显示成课表事件。Flutter action 读取
完整本科页面，并在失败时显示真实响应未确认；合法的九列表头无数据才显示空结果。

本轮使用的检查命令是：

```bash
cargo fmt --manifest-path rust/Cargo.toml --all -- --check

cargo check --manifest-path rust/Cargo.toml --locked --all-targets

flutter_rust_bridge_codegen generate

cargo test --manifest-path rust/Cargo.toml --locked \
  --test registrar_exam_contract -- --test-threads=1

cargo test --manifest-path rust/Cargo.toml --locked \
  --test registrar_contract -- --test-threads=1
```

Rustfmt 已通过。Cargo 目标测试已启动并通过 15 个测试、0 个失败。编译过程中只有既有的 dead-code warning，没有影响本切片结果。测试覆盖请求行和 percent encoding、无 request body、同一 Registrar Cookie 会话、origin/path/query/status/content-type/login/business failure 校验、九列表格、合法 header-only 空结果，以及不会把课表、成绩或旧 JSONP 误判为考试。当前代码仍保持 fail closed，不会返回固定成功、固定空数组或演示数据。

Registrar contract 回归测试也已通过 11 个测试、0 个失败，覆盖既有课表/成绩边界、ticket 登录和新考试页面共用 Cookie 会话的 transport 行为；其中旧的 `fetch_exam_page()` 入口也通过了同一精确考试页请求和 Cookie fixture。

runtime fixture 还覆盖了本科 DTO 映射、精确 GET 目标、日期语义 fail closed 和研究生 route fail closed。FRB 生成文件由 `flutter_rust_bridge_codegen generate` 更新，Flutter 的 service catalog/action route 测试确保 `read_exams` 只有在 Registrar 真实 session proof 被广告后才有对应 action。
