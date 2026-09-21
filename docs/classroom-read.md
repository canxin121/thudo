# 教室可用性只读切片

本切片只覆盖教室楼栋目录和每周教室状态读取。它没有修改 runtime、service catalog、FRB、Flutter 或宿舍代码，因此当前提交的能力边界是 Rust adapter 加真实 TCP contract fixture；产品层接入需要单独的集成变更。

## 协议证据

核对了本地 [dorm-classroom-audit.md](dorm-classroom-audit.md)、[reference-audit-2026.md](reference-audit-2026.md) 和 [campus-services-audit.md](campus-services-audit.md)。核心行为与近期公开实现交叉一致：

- 当前公开 [thu-info-app](https://github.com/thu-info-community/thu-info-app)，核验 HEAD 为 [`bddda4ec23daba4a579d9802928149dc2f0dffac`](https://github.com/thu-info-community/thu-info-app/tree/bddda4ec23daba4a579d9802928149dc2f0dffac)，其 `packages/thu-info-lib/src/lib/basics.ts` 仍使用默认 roaming selector `40470BB47E0849E9EF717983490BC964`。
- 楼栋目录是 `GET /portal3rd.do?url=/portal3rd.do&m=jasJy_Xs_Js_index`。实现只接受 `.w30` 容器内、`href` 以 `/http/` 开始且目标路径落在 `pk.classroomctrl.do` 的链接，并从链接中读取 `m=qyClassroomState`、`classroom`、`weeknumber`。没有经过校验的链接不会被当成楼栋数据。
- 每周状态是 `GET /pk.classroomctrl.do?m=qyClassroomState&classroom=...&weeknumber=...`。`classroom` 查询值按公开实现的行为使用 GB2312 字节百分号编码；本切片不会用 UTF-8 替代它。
- 周页面读取 `#weeknumber option`、前七个 `[colspan=6]` 日期头和 `#scrollContent>table>tbody`。每行必须有三个前置单元格和恰好 42 个状态单元格，42 个槽位按周一开始排列。
- 已观察的状态类 `onteaching`、`onexam`、`onborrowed`、`ondisabled` 分别保留为 occupied、exam、borrowed、disabled；移除 `colBound` 后没有状态类的是 free。未来或部署特有的状态类保留为 `Unknown { class_name }`，不会被静默折算成 free。

公开实现的 HTML parser 和 mock 没有复制进本仓库。当前 `thu-info-app` 根许可证是 Business Source License 1.1，Additional Use Grant 为 None；本切片只采用路由、字段、选择器和状态行为作为证据。历史 [Starrah/THUCourseHelper](https://github.com/Starrah/THUCourseHelper) README 声明 MIT，并记录过“查询教室资源”产品功能，但没有提供本切片所需的当前直连路由和响应契约，因此只作历史产品交叉参考，没有用它猜测接口。

## Rust 边界

[classroom_read.rs](../rust/src/classroom_read.rs) 提供：

- `ClassroomReadProfile`，固定 GET method、相对 path、query 和空 body，并暴露经过审计的 roaming selector；
- `ClassroomReadAdapter::try_with_transport`，强制接收调用方已有的 `CampusHttpTransport`。INFO/WebVPN handoff、楼栋目录、状态查询共用这个 transport 的 Cookie jar；adapter 不自行登录，也不复制会话；
- `ClassroomBuildingList::business_proof`，目录必须先成功通过 HTTP、来源、登录页、路径和 HTML 结构校验，随后状态请求必须使用同一个 adapter 产生的、绑定到同一 Cookie transport 的 classroom business proof；INFO 已认证状态本身不能替代它；
- base origin、WebVPN mapping path、最终 path、最终 query 和跨源 `Location` 检查。HTTP 200 登录页、WebVPN 页面、跨源跳转、同源错误路由、非 HTML 响应都不会进入 parser；
- 标准 GB2312 字符映射和百分号编码。返回的 `search_name` 会从楼栋链接的 ASCII/UTF-8/GB2312 百分号值恢复成 Unicode，再按 GB2312 编码发出状态请求；
- 严格 HTML 结构 parser。楼栋目录没有已验证链接时是 `EmptyBuildingList` 错误；周页面在 week/date/table 结构完整但没有任何行时才返回合法空结果；
- `ClassroomSlotStatus::Unknown`，保留未识别 class，避免未知状态被报告为可用；
- 错误分类：session expired、上游 timeout/缺页业务失败、HTTP status、unexpected origin/path、deployment drift、schema/parser failure 和 proof mismatch 分开处理。错误不携带响应 body、Cookie、ticket 或 WebVPN opaque mapping。

`rust/tests/classroom_contract.rs` 用本地 TCP server 验证真实 HTTP wire contract：

- 楼栋请求和状态请求都是 GET，路径、query 顺序、GB2312 `%C7%E5%BB%AA%D4%B0` 参数以及空 body 都被检查；
- 第一响应设置一个脱敏的 fixture Cookie，第二请求必须带同一个 Cookie；
- 42 个槽位和 free/occupied/exam/borrowed/disabled/unknown 状态被逐项检查；
- 结构完整的无行状态页作为合法空结果，空楼栋目录作为明确错误；
- HTTP 200 登录页、timeout 业务页、跨源跳转、同源路径漂移、坏楼栋链接和 41 槽位页都被拒绝；
- 不使用真实账号、密码、验证码、Cookie、ticket 或当前校园响应。

外部服务当前是否可达仍需要在已有统一认证会话上做授权的只读 live probe；本切片没有把静态公开实现或本地 fixture 当成线上可用性证明。
