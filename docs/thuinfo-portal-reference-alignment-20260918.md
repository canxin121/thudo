# THUInfo 门户登录/跳转实现逐段对照与修正

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

项目：`/Volumes/Rc20/Projects/shuimuli`。对应真实运行：`run-20260918T112326Z-ea814b7b5bca43dc912e4fddc029d88f`。

## 1. 这次日志能证明什么

统一认证已通过，而且这次真实日志中已经出现上一轮缺失的三个后续请求：Identity 的 `redirect2Jsp` → OAuth → WebVPN 回调及终止页。WebVPN 回调返回了 Cookie 更新。主认证共 11 次 HTTP 请求；本轮不再重改这个已经取得真实证据的分支。

门户验证随后执行目标应用登录、验证码发现/发送/验证、回调页读取、OAuth `307` 和 WebVPN `302`，共 8 次请求；在后续目标发出前返回 `portal_resume_sso_route`。旧日志没有记录这个被拒绝目标的路由类别，故不能从现有记录还原它的完整 URL，或断言就是某一种映射字符串。

完整原报告还显示：后续校园卡会话未完成，账户和交易未执行。本轮不据此断言校园卡金额解析再次失败，也不替用户重发校园卡验证码。

原真实 `report.json`、`report.md` 和全部 JSONL 文件保留原样，修改前后 SHA-256 一致。没有将旧失败改写成通过，没有读取或保存密码、验证码、Cookie、ticket、CSRF 或原始业务响应。

## 2. 实际阅读和执行的参考源码

参考目录：`/Volumes/Rc20/Projects/thu_reference/thu-info-app`。

本地 HEAD：`1dd651b331d2401caa016e141ad12d00ca5375e6`。以下三个源码文件的 Git 工作区状态均干净，并单独保存了内容摘要。这里不把固定 checkout 说成学校现网的实时协议规范。

| 参考位置 | 本次对照内容 |
|---|---|
| `packages/thu-info-lib/src/lib/core.ts:78–90` | `getWebVPNUrl` 的原始 URI 拼接、已经是 OAuth URL 时原样保留 |
| `core.ts:102–157` | `twoFactorAuth`：方式发现、发送、校验、可选可信设备保存、读取 `redirectUrl` |
| `core.ts:158–239` | 主 WebVPN/Identity 登录与 callback 后的门户 `roam("id", ...)` |
| `core.ts:251–359` | `roam` 各策略，重点比较 `id` 与 `card` 的差异 |
| `src/utils/network.ts:105–146` | Node 逐跳 fetch、Cookie 更新、相对 Location 解析和方法转换 |
| `src/utils/network.ts` 其余部分 | uFetch 的 200/201、编码和读取策略，以及浏览器/React Native/Node 跳转分支 |
| `src/constants/strings.ts` | WebVPN、ID、INFO 映射、Cookie CSRF、个人信息证明等固定 endpoint |

完整读取了 `core.ts` 的 454 行和 `network.ts` 的 411 行，而非只检索几个函数名。

### 不只是人工对照

`reference-oracle.cjs` 从上述文件提取实际函数体，在本地 Node 隔离上下文中执行，不导入应用，不访问校园网络：

- 实际 `getWebVPNUrl` 产生 **8 组精确 URL 字节向量**，覆盖 `/`、query、`%2B/%3D`、字面 `+`、多个 query 参数、默认端口和已选定 OAuth URL。
- 实际 `twoFactorAuth` 与 `roam("id")` 在注入合成响应后完成 **7 次高层 uFetch 调用**。仅输入固定假账号/假密码/假验证码，输出记录只保存阶段、方法和字段名。
- `reference-fetch-oracle.cjs` 实际执行 `fetchWithNodeRedirects`，跑完 **4 次合成 GET** 的 `307 → 302 → 302 → 200` 链，验证相对 Location 不被二次包装、Cookie 在下一跳使用。

`cheerio` 和加密函数在该高层 oracle 中只是受控桩，用于隔离流程与 URL；没有将其误称为学校页面解析或真实密码学的端到端验收。独立 Rust HTTP fixtures 则验证了实际本地请求分发。

生成的 `portal_thuinfo_fixtures.json` 是合成输入和参考 helper 的真实输出，不含学校实际登录票据。Oracle 脚本、结果和参考文件摘要在 `.local/thuinfo-portal-alignment-20260918/`。

## 3. 逐阶段差异和本次修正

### 3.1 `uri` 是已经形成的 URL，不是表单字段

THUInfo 的 `getWebVPNUrl` 原样拼接：

```text
.../lb-auth/lbredirect?scheme=https&host=info.tsinghua.edu.cn&port=443&uri=/f/info/...?...ticket=FIXTURE%2Babc%3D
```

旧 Rust 两个实现都使用 `query_pairs_mut().append_pair("uri", ...)`，变成：

```text
...&uri=%2Ff%2Finfo%2F...%3Fticket%3DFIXTURE%252Babc%253D
```

这不是同一份线上字节表示。旧测试把 query 用表单语义解码后再比较，因此掩盖了对 `%`、`+`、`/` 和内层 query 的再编码。

现在新登录和恢复导航共用 `portal_resume::broker_target`，保留 path/query 的原始 URL 表示；runtime 不再维护另一份拼接实现。8 组执行参考函数所得的结果逐字节相同。

服务器已经提供 OAuth 地址时保持原 URL。验证同时支持参考库的原始 `uri` 尾部和服务器提供的旧式完整编码 `uri`，但固定要求 INFO、HTTPS、443，禁止外层 `scheme/host/port/uri` 重复或被内层参数覆盖。未知来源、userinfo、fragment、非法转义和控制字符仍拒绝。

这部分有意保留比参考库字符串 `search("oauth.tsinghua.edu.cn")` 更严格的实际 origin 验证，不接受包含同样字样的恶意域名。

### 3.2 包装发生在进入服务时，不发生在每一跳 HTTP Location 上

THUInfo `roam("id")` 在拿到成功页目标后调用一次 `getWebVPNUrl`，然后 `uFetch` 的网络循环只解析并跟随服务器的 `Location`。

旧 Rust 在 `navigate_from` 每一次迭代都调用 `broker_target`。如果服务器已经把下一跳指定为直接 INFO URL，代码会再次包装为 OAuth，可能回到已经访问过的 broker 地址，随后把循环报告为普通 `sso_route`。

现在仅初始服务目的地或新完成的 Identity 成功页目标进入 broker 包装；普通 HTTP Location 不改写。直接 INFO Location 仍必须是固定允许的 INFO origin，不能扩展到任意站点。全部请求继续经过共享 `CampusHttpTransport` 和原有节流。

### 3.3 相同映射的根路径不应被误认为逃逸

旧代码只接受以 `/https/<固定映射>/` 开头的路径，拒绝同一映射的 `/https/<固定映射>` 根路径。参考 fetch 会把它作为正常的一跳访问，接收后续的相对重定向。

现在允许精确匹配的同一映射根及原有子路径。不接受 `<映射>-other`、另一映射、重复编码、编码点路径、反斜线或非法/控制转义；不通过放开整个 `/https/` 来绕过验证。

本地 HTTP 测试使用参考相同的四跳模型，验证请求 URL、相对解析、根目录规范化和 Cookie 携带，不仅测试一个字符串谓词。

### 3.4 HTTP 200 门户页不等于还要浏览第一个菜单链接

THUInfo `uFetch` 到达成功 HTTP 页面后返回正文，不自动读取页面的普通菜单链接。

旧 `navigate_from` 在认可目标终止页之前，先扫描页面中的普通链接，因此账号设置、导航链接等可能被当作新的认证续接，引起多余请求或失败。

现在先识别已抵达的干净目标映射页/已进入门户流程的网关终止页。普通菜单不会触发额外 GET、重新登录或退出登录。尚未完成的 Identity 页面仍沿用明确的成功标志和受约束的静态续接，未执行任意脚本。

### 3.5 HTTP 状态语义与参考 fetch 对齐

只将 `301/302/303/307/308` 作为 HTTP 重定向；成功导航状态为参考 uFetch 的 `200/201`。

`200` 携带 Location 元信息不再被误认为跳转；`204/206/300/304` 不被当成有效完成，也不根据它们的 Location 继续读取。登录凭据 POST 的方法转换依旧由已有共享 transport 处理，本次没有新增凭据重试。

## 4. 跳转完成仍必须取得业务证明

参考库本身也把顶层登录、门户 roam、`getCsrfToken()` 和后续个人信息请求分开。Rust 保留这一重要边界：

1. 门户导航完成。
2. `/wengine-vpn/cookie` 取得 INFO 目标 jar 的 CSRF。
3. `grjbxx` 返回匹配当前 Identity 用户的 `ryh`。
4. 只有以上证据通过才设置 `portal_bootstrapped`。

新增组合测试分别覆盖空 CSRF、错误账号和正确账号：前两者依然失败，只有正确证据通过。页面返回 200、Cookie 存在或“导航完成”事件不能单独创建 INFO 能力。

没有照搬参考 Node 分支把所有站点 Cookie 压成一个字符串的方式。Rust 继续遵守域、路径、Secure、过期等 Cookie 隔离规则，多个服务共享的是同一个受约束的 store，而不是一个跨域通用 Cookie header。

## 5. 新日志不再把不同拒绝压成一个代码

新增 `portal_route_decision`，仅包含固定词表的路由类别、决策和 hop 序号：

```text
route_class: webvpn_info_root / webvpn_info_resource / webvpn_other_mapping /
             webvpn_control_route / webvpn_invalid_encoding /
             oauth_broker / oauth_callback / identity_form / foreign_origin ...
route_decision: dispatch / http_location / reject_route / reject_cycle /
                reject_response / reject_location / navigation_complete
```

不记录实际 URL、路径、query、主机、票据、账号或正文。日志私密性测试也验证任意伪造的字段值不会因使用新字段名而泄漏。

对应终端原因区分为 `portal_navigation_target_rejected`、`portal_navigation_cycle`、`portal_navigation_response_rejected`、`portal_navigation_location_missing` 等。下一次真实报告若仍失败，将能区分映射不匹配、编码异常、重复地址或其他已定义类别，而不要求用户公开敏感 Location。

## 6. 保留的交互与安全差异

THUInfo 源码某些分支最多尝试两次密码提交，roamingWrapper 也会自动重登录。本项目按用户此前要求不复制这些自动重放：每个明确交互只执行一次；验证码发送由用户确认；未知消费结果不自动重复。

主认证和目标门户可能分别要求二次认证，这在参考的 `login → roam("id")` 阶段划分中存在，不能靠忽略第二次挑战消除。当前进程没有旧会话可复用时，不从浏览器、系统钥匙串或其他账号仓库提取凭证；若用户明确启用自动续接，只读取当前账号和设备绑定的 Shuimuli 私有凭证记录。

图形验证码、服务明确拒绝和未知页面都仍是失败，不补假数据或标为通过。校园卡、TUNet、学堂和教务的其他业务解析本轮未修改。

## 7. 本轮验证和交付记录

新增 16 项 Rust 回归全部通过。其中 8 项实际先失败后修正；其他项覆盖安全边界、Cookie、CSRF/账号和不多发请求的正常控制。原有 320 条 passed 台账逐项保留，未重跑；累计 336 passed 不代表本轮重跑了全部测试。

首次新测试编译有一处 import 模块归属错误，纠正后建立失败基线；没有把编译失败计为产品缺陷或测试成功。全部过程保留在审计目录。

`cargo check --offline --locked --all-targets --features terminal-check` 通过，保留既有未使用代码警告。终端程序已通过实际启动器重新构建，`--plan --case portal_bootstrap` 仅列出统一认证和门户两项，没有产生登录请求。

生产变更限于 `portal_resume.rs`、`api/runtime.rs` 及安全日志字段。没有修改 Flutter/Dart、生成桥接、Cargo 依赖或参考仓库源码。原生 App 更新的最终状态在 `native-integration.json` 和 `verification-summary.json` 中，安装前保留旧框架及签名备份。

实际原生构建已成功完成并安装，状态为 `installed_and_verified`：保留 3,713 个既有非 Rust 导出，Rust/Dart 桥接哈希 `-189388060` 一致，整个 App 的 deep/strict 签名检查通过。已有 Flutter kernel、Dart 动态库和 Flutter 引擎二进制摘要不变，没有启动 App。

原生构建使用此前本机确认的 macOS 12.0 命令行覆盖，未修改工程部署版本或全局 Xcode；既有模拟器组件版本警告保留在日志中，没有将它们当作校园接口失败。此次构建通过单个被监控的进程完成，没有超时后重叠启动另一份编译。

详细资料目录：`.local/thuinfo-portal-alignment-20260918/`，包含真实报告摘要、参考源文件摘要、两个离线 oracle、精确测试向量、源码 diff、测试台账和构建结果。

## 8. 历史验收边界与当前入口

本轮没有发起新的校园请求或登录。旧日志不能证明被拒绝 URL 的确切字节，因此不能把“源码/参考一致、本地模型通过”直接等同于学校现网已恢复。原文中的 Shuimuli 终端复验步骤已退役并删除，不应按历史命令发起登录或请求。

当前 Rust 后端回归与真实只读验收请按 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md) 执行；本历史报告不是当前线上证据。
