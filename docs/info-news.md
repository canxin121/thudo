# INFO 新闻/公告真实读取切片

这个切片覆盖 INFO WebVPN 会话建立之后的新闻列表、关键词搜索和详情读取。Rust 代码把
请求计划、共享 Cookie/CSRF 会话、HTTP 响应分类和 JSON 解析分开；调用者只会在协议证据
完整时得到 `NewsPage` 或 `NewsDetail`。请求和会话层不在 Flutter 层重新实现 URL、Cookie、
CSRF 或服务票据；详情正文由 Rust parser 统一解码后再交给既有 DTO 边界。详情 action 同时接受列表返回的相对/同源文章链接和已经解析出的 `xxid`：传入链接时先 GET 文章页提取严格的 `var xxid`，再请求详情 JSON；传入 ID 时直接请求详情 JSON。

## 证据边界

主要行为证据来自公开参考实现
[`thu-info-community/thu-info-app`](https://github.com/thu-info-community/thu-info-app)，本轮核验
HEAD 为 [`bddda4ec23daba4a579d9802928149dc2f0dffac`](https://github.com/thu-info-community/thu-info-app/tree/bddda4ec23daba4a579d9802928149dc2f0dffac)。对照文件是：

- `packages/thu-info-lib/src/lib/news.ts`；
- `packages/thu-info-lib/src/lib/core.ts`；
- `packages/thu-info-lib/src/utils/network.ts`；
- `packages/thu-info-lib/src/constants/strings.ts`。

参考实现的可复核行为是：它先通过
`/wengine-vpn/cookie?method=get&host=info.tsinghua.edu.cn&scheme=https&path=...`
取得 `XSRF-TOKEN`，再用同一 Cookie jar 访问 INFO WebVPN 路径。列表是 GET，搜索是
POST 表单，详情是 GET；搜索表单只有 `esParamClass` 这个字段，字段值是 JSON 字符串。
参考实现的代码和 BSL-1.1 许可只作为协议行为证据使用，没有复制实现、fixture、UI 或
部署映射。

## 会话边界

`InfoSessionAdapter` 接收已经由统一认证使用的 `CampusHttpTransport`。这个 transport
拥有 reqwest Cookie jar，因此 INFO 的 Cookie 与身份登录产生的 Cookie 保持在同一个会话
中。`establish` 的顺序是：

1. 要求 `ServiceId::Identity` 已经是 `Authenticated`；
2. 请求 WebVPN cookie bootstrap，并从响应头、响应正文或同一 Cookie jar 严格提取
   `XSRF-TOKEN`；
3. 访问 INFO `onlineAppRedirect`，发送 `yyfwid`、`_csrf` 和 `machine=p`；
4. 解析 `object.roamingurl`，拒绝缺失、错误类型、业务失败、空值和控制字符；
5. GET 服务 handoff URL，并要求最终 URL 仍在配置的 WebVPN origin 和 target prefix 下，
   响应是非登录 HTML 服务页；
6. handoff 可能刷新 WebVPN 的 `XSRF-TOKEN`；因此重新执行 cookie bootstrap，再使用
   最新的 Cookie 和 CSRF 实际 GET 新闻列表 endpoint，并严格解析 `object.dataList`；
   完整合法的空数组可以作为“已访问到真实 INFO API”的结果；
7. 只有以上步骤全部成功，才把 INFO session 标记为 `Authenticated`，并绑定 CSRF。

服务 handoff 的 200 状态、非空正文、JSON `{}`、纯文本和登录页都不能单独证明会话成功；
即使 handoff 是普通的非登录 HTML，也必须通过一次真实新闻 API 的 envelope 检查。
返回的 WebVPN URL 只在 Rust 内部保留，并且 Debug 输出会隐藏它。

所有 bootstrap、handoff 和新闻请求都会检查最终 origin；如果共享 transport 因重定向策略
停在带有跨源 `Location` 的响应，Rust 会返回 origin 错误，不会跟随到统一认证或其他外部
站点。即使响应是 HTTP 200，只要 `Location` 无法解析或指向其他 origin 也会失败，也不会
把 `Location` 或请求 URL（其中可能含 `_csrf`）写入错误文本。

主 INFO handoff 的最终路径必须落在配置的 INFO target prefix 下。图书馆等其他 INFO
应用通过 `additional_roaming` 使用独立的 `yyfwid`；它可以返回同一 WebVPN origin 下的
另一段不透明 mapping，不能套用主 INFO prefix，也不能由客户端猜测 mapping token。该
handoff 只接受非根、非 `/wengine-vpn`、非统一认证登录路径，拒绝 userinfo、fragment、
路径遍历和控制字符，并在真实服务 HTML proof 前再次检查 origin 和 mapping path。返回的
URL 只在 Rust 内部交给图书馆 adapter。

列表、搜索和详情在发送业务请求前都会再次确认 INFO session 状态和已有 CSRF 绑定，随后
通过同一个 Cookie jar 重新执行 cookie bootstrap，使用当前的 CSRF 值。这样，其他 INFO
应用 handoff 或服务端刷新 XSRF-TOKEN 后，新闻请求不会继续携带旧 token。CSRF 值只在
最终 request builder 中加入，不进入 request plan、DTO 或错误文本。

## 请求协议

标准 `NewsProfile` 的三条路由和参数如下。WebVPN target prefix 由调用者提供，因此下表
只记录服务相对路径。

| 操作 | 相对路径 | method | query | form |
| --- | --- | --- | --- | --- |
| 列表 | `/b/info/xxfb_fg/xnzx/template/more` | GET | `oType=xs`、`lydw`、`lmid`、`currentPage`、`length`、`_csrf` | 空 |
| 搜索 | `/b/xnzx/search/info/xxfb_fg/teacher/getMobilePageList` | POST | `_csrf` | `esParamClass=<JSON>` |
| 详情 | `/b/info/xxfb_fg/xnzx/template/detail` | GET | `xxid`、`preview=`、`_csrf` | 空 |

列表默认发送 `lydw=` 和 `lmid=all`，因为参考实现的基础 URL 已经包含空 `lydw`，并且
在没有 channel 时追加 `lmid=all`。页码从 1 开始，`length` 当前限制为 1 到 100。
`source_id`、`channel_id`、关键词和 channel 过滤标签都是调用者输入，不在 Rust 中猜测
部署专属标识。

搜索 JSON 与参考实现一致：

```json
{
  "params": {"bt": "关键词", "tag": "关键词", "xxfl": "关键词"},
  "filterParams": {"lmmcgroup": "可选的频道中文标签"},
  "orderMap": {"sort": "time"},
  "matchExact": "是或否",
  "currentPage": 1
}
```

`filterParams` 在没有过滤标签时仍发送空对象。Rust 使用 reqwest 的 query/form 编码，
不会预先拼接或双重编码中文、空值、`&` 或百分号。

## 已知响应 wrapper

每种操作只接受参考实现已经证明的 wrapper，wrapper 不会在缺失时被另一个字段替代：

| 操作 | 允许的 JSON 形状 | 记录数组/对象 |
| --- | --- | --- |
| 列表 | 根对象，可带 `result:"success"`；必须有 `object` 对象 | `object.dataList` |
| 搜索 | 根对象，可带 `result:"success"`；必须有 `object` 对象 | `object.resultsList` |
| 详情 | 根对象，可带 `result:"success"`；必须有 `object` 对象 | `object.xxDto` |

列表参考响应通常没有 `result`，因此列表和搜索 parser 在 `result` 缺失时仍依据完整的
collection shape 判断；只要 `result` 出现，它必须是字符串 `success`（忽略大小写）。
`result` 是其他值、错误类型或业务失败时，不会继续读取数组。 `dataList`、`resultsList`
和 `xxDto` 之外的 `data`、`rows`、顶层数组或任意“看起来像列表”的字段都不会被猜测
成成功 wrapper。

列表记录要求 `bt`、`url`、`xxid`、`time`、`dwmc_show`、`yxzd`、`lmid`、`sfsc` 具备
参考实现对应的类型。搜索允许 `yxzd:null`，并将其规范为 `topped=false`。所有记录都
必须完整有效；单条畸形记录会使整页失败，不返回部分数据。标题和常见 HTML entity/百分号
编码会被解码，标题 markup 会被移除。链接 parser 只接受 origin-relative 路径或 `http`/
`https` 绝对 URL，并拒绝 `javascript:`、`data:` 和其他 scheme、userinfo、fragment、
控制字符、畸形 percent escape、路径遍历和双重编码的危险 escape；最终使用链接时仍必须
另行执行 WebVPN origin/redirect 策略。

详情链接若不是 WebVPN 同源 target 路径、被跨源重定向、返回登录页或没有可用 `xxid`，都会失败。文章页只在真实 `<script>` 块中找到精确的
`var xxid = "...";` 或单引号形式时才提供 ID；注释、普通 HTML 文本、缺少分号、空值、
控制字符和转义值都不构成 proof。详情要求 `object.xxDto.bt` 和非空的 `object.xxDto.nr`，可选 `xxid` 与 `fjs_template`。正文按
参考接口解码为 `content_html`，同时生成纯文本 `summary`；附件只返回 `wjid` 和 `wjmc`
数据，不在这个切片中拼出携带 CSRF 的下载 URL。请求的 article id 仅在服务成功但 DTO
没有 `xxid` 时补入结果，这对应参考实现不要求 DTO 回显 `xxid` 的行为。

## 响应分类

解析器和会话层保持这些状态的区别：

| 证据 | Rust 结果 |
| --- | --- |
| 非 2xx 新闻响应 | `InfoSessionError::NewsHttpStatus` |
| 最终 URL 或未跟随的 `Location` 跨出 WebVPN origin | `InfoSessionError::NewsUnexpectedOrigin` |
| 最终 URL 离开配置的 WebVPN target prefix | `InfoSessionError::NewsUnexpectedPath` |
| 200 登录 HTML、登录 URL 或登录标记 | `InfoSessionError::LoginRequired` |
| JSON `result` 非 success 且不是登录标记 | `NewsParseError::BusinessFailure` 或详情对应错误 |
| JSON 语法错误 | `NewsParseError::MalformedJson` 或详情对应错误 |
| 缺失/错误 wrapper、错误字段类型、畸形记录 | `NewsParseError::MalformedPayload` 或详情对应错误 |
| 完整合法的 `dataList:[]`/`resultsList:[]` | `NewsPageClassification::EmptyList` |
| 完整合法且有记录 | `NewsPageClassification::Data` |

因此，HTTP 200 不等于成功，登录页不会变成空数组，缺少 collection 也不会变成空页。
空列表只有在正确 endpoint 返回正确 wrapper、JSON 可解析、业务 result 允许、数组和每条
记录的形状都通过时才成立。

## 测试证据

允许修改范围内的测试包含：

- portal query/form 请求计划、`result` 业务失败和 HTML entity URL；
- WebVPN Cookie/CSRF bootstrap、同一 Cookie jar 的 handoff 和新闻请求；
- 列表 GET、搜索 POST form、详情 GET 的 path/query/form 断言；
- `dataList`、`resultsList`、`xxDto` 三种 wrapper；
- 文章链接的两段式读取：HTML 页面中的 `var xxid = "..."`/单引号形式，以及随后 `xxDto` JSON；缺少变量不会降级为空正文或旧式任意 HTML；
- 200 登录页、非 JSON handoff、业务失败、空列表、畸形 JSON、错误字段类型和畸形记录；
- handoff 后重新 bootstrap CSRF、HTTP 200 外部 `Location`、跨 mapping 的图书馆 handoff，
  以及不安全 mapping path；
- HTML content type 携带 JSON 时仍交给严格 JSON parser；
- Debug 输出不泄露 URL、Cookie、CSRF、token、article id 或原始 HTML。

可复核命令是：

```text
cargo test --manifest-path rust/Cargo.toml --locked --offline info
rustfmt --edition 2024 --check rust/src/info.rs rust/src/info_client.rs rust/src/info_session.rs rust/src/info_news.rs
```

测试 fixture 使用本地 HTTP server 验证真实 method、路径、Cookie、query 和 form wire
形态；它不把 fixture 的 HTTP 200 当成授权证据。当前文档和实现只声称静态协议与本地
transport fixture 已验证，真实账号请求仍应在授权的运行环境中单独记录脱敏状态。
