# 宿舍/电费只读垂直切片

本切片实现电费子系统的两个只读 GET：余电详情和缴费历史。代码保持在
`rust/src/dorm_electricity_read.rs`，TCP 契约测试在
`rust/tests/dorm_electricity_contract.rs`。按照本次任务边界，没有修改 runtime、服务目录、`lib.rs`、Cargo 配置或 Flutter。

## 已核对的证据

本地协议边界来自：

- [`docs/dorm-classroom-audit.md`](dorm-classroom-audit.md) 的 Dormitory/electricity profile、WebVPN Cookie 复用、精确路径和 HTML selector 记录；
- [`docs/reference-audit-2026.md`](reference-audit-2026.md) 对近期参考仓库和许可证边界的记录；
- [`docs/campus-services-audit.md`](campus-services-audit.md) 的只读优先顺序、GBK 说明和充值排除规则。

外部公开实现交叉核对到以下三组行为证据：

1. [thu-info-community/thu-info-app 的 `dorm.ts`，提交 `bddda4ec23daba4a579d9802928149dc2f0dffac`](https://github.com/thu-info-community/thu-info-app/blob/bddda4ec23daba4a579d9802928149dc2f0dffac/packages/thu-info-lib/src/lib/dorm.ts) 是本次审计时的最新公开提交。它继续使用电费 roaming selector `0a993de7e533cd43a594459abdcab27d/1`，并对以下路径执行 GET：

   - `/Netweb_List/Netweb_Home_electricity_Detail.aspx`；
   - `/Netweb_List/netweb_ele_pay_record.aspx`。

   该实现还确认余额页的两个精确 ID：
   `Netweb_Home_electricity_DetailCtrl1_lblele` 和
   `Netweb_Home_electricity_DetailCtrl1_lbltime`；历史页使用 `.myTable tr`，数据行有六个 `td`。

2. [同一仓库的当前 `strings.ts`](https://github.com/thu-info-community/thu-info-app/blob/bddda4ec23daba4a579d9802928149dc2f0dffac/packages/thu-info-lib/src/constants/strings.ts) 与本地 pinned 快照中的 mapping 形状一致：服务是在 INFO/统一认证之后通过 WebVPN 进入，应用层继续复用同一 Cookie jar。这里把 WebVPN mapping 当作调用方传入的 opaque base URL，没有拼接或猜测 mapping token。

3. 两个独立的历史实现确认了同一页面行为：[thuservices 的
   `TsinghuaElectricityBillChecker.py`](https://github.com/thuservices/thuservices/blob/f98accc297ed5e2d7519cd4e455048ae844c5209/misc/TsinghuaElectricityBillChecker.py)
   读取同一个余额 ID，并将家园页按 GBK 解码；[TsinghuaElectric 的
   `elec.py`](https://github.com/WhymustIhaveaname/TsinghuaElectric/blob/f378e6a72ad1af5e39153213bdf7f0fbc62001d3/elec.py)
   也读取同一余额和更新时间 ID。它们是行为交叉证据，不是本实现的代码来源。

当前公开 `dorm.ts` 的历史 mock 给出了六列中已有稳定证据的相对位置：第 2 列是序号、第 3 列是时间、第 5 列是金额、第 6 列是状态（按 1 起始计数）。Rust 保留全部六列，同时只把这些已观察字段映射为 typed 值；没有给两个未命名的空列编造业务含义。

## 实现边界

`DormElectricityProfile` 只生成两个 GET plan，并在 plan 中保留：

- 电费 WebVPN target selector `0a993de7e533cd43a594459abdcab27d/1`；
- 精确 path；
- `ExistingInfoWebVpnSession` 前置条件；
- 不包含 Cookie、ticket、CSRF、账号或绝对 WebVPN mapping。

正常运行时，runtime 之后可以把完成统一认证和 INFO/WebVPN roaming 的同一个
`CampusHttpTransport` 传入 `DormElectricityAdapter::try_with_transport`。该 transport 的 clone 共享 Cookie jar。适配器不自行猜测 roaming URL，也不创建第二个会话；只有
`read_remainder_with_proof` 或 `read_payment_history_with_proof` 返回的
`ElectricityBusinessProof` 才是本 adapter 的电费业务 proof。INFO 的已认证状态不能单独替代它。

请求响应会按以下顺序校验：

- HTTP 200；401/403、最终 URL 登录路径、统一认证登录表单、纯文本 `WebVPN timeout` 页面归类为 `SessionExpired`；带 BOM 或空白的空响应归类为 `EmptyBody`；
- 最终 URL 必须和配置 origin 相同，path 必须仍在 opaque mapping 下，并且必须精确等于当前 GET route；
- Content-Type 必须是 HTML/XHTML（没有声明时仍交给 HTML parser 判断）；
- 余额页面必须唯一出现两个精确 ID；余额必须是有限且有界的数字，更新时间必须是合法的 `YYYY-M-D H:M[:S]` 或 `YYYY/M/D H:M[:S]`；
- 历史页面必须唯一出现 `.myTable`，且至少有 header/footer 两行；每个数据行必须有恰好六个 `td`，序号（如果存在）、日期时间、金额和状态分别校验；
- 只有存在结构化 table、header 和 footer、但没有数据行时，才返回合法空历史。缺 table、坏 row 或登录页面都不会变成空数组。

响应正文不会进入 error variant 或 `Debug` 输出。parser 的错误只带稳定字段名和行号，避免把 HTML、Cookie 或服务端回显带入上层。

ASP.NET `__VIEWSTATE` 和 `__VIEWSTATEGENERATOR` 只在公开实现记录的充值 POST 页面使用；本切片没有 recharge POST、`banksubmit`、支付跳转或充值成功判断，因此不会读取或保存 ViewState。充值仍是明确的后续写操作边界。健康图表虽然有 bootstrap path 和 selector 证据，但第二个响应的 MIME/载荷语义仍不够稳定，本切片也没有把它伪装成可用数据接口。

## TCP 契约覆盖

`dorm_electricity_contract.rs` 使用真实 `TcpListener`，不是 mock HTTP client。它覆盖：

- synthetic handoff 设置非秘密 Cookie 后，余电和历史两个 GET 都复用同一 Cookie jar；
- opaque mapping 前缀和两个精确请求行；
- GBK 声明的 HTML 页面、余额数值、更新时间、六列历史行和状态解析；
- 结构完整的合法空历史；
- 缺 table、只有 header、坏日期、`NaN`、坏金额、坏登录页和过期页；
- HTTP 200 登录页不能证明统一认证或电费服务会话；
- 带用户信息、query ticket 的 base URL，以及只读 profile 中出现写路由，都会被拒绝。

测试 fixture 中的会话值只是用于断言 Cookie 复用的合成 sentinel，不是账号或生产凭据；测试不会输出请求正文、Cookie、ticket、验证码或完整响应。

## 当前未实现

- 健康图表最终 payload 的二次请求和语义解析；
- 充值、支付、充值记录写回、宿舍密码修改；
- runtime/service catalog/Flutter 接入。

最后一项是本次文件范围的明确约束，待切片通过后再由上层集成。
