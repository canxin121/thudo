# 图书馆读服务

图书馆读服务的 Rust 实现位于 [`rust/src/library_read.rs`](../rust/src/library_read.rs)。当前垂直切片覆盖目录和区域、区域开放时段、指定时段座位可用性，以及独立的座位 Socket 状态 GET。组合入口会执行两个真实 GET，并按 `seatId` 合并为带 `socket_status` 的座位 DTO。请求会通过已经完成 INFO/WebVPN 交接的 `CampusHttpTransport` 执行，返回值是经过校验和归一化的 Rust DTO。

## 已实现的请求

`LibraryReadProfile` 只生成相对路径。WebVPN 映射目录来自 INFO 的服务交接结果，由调用方传给 `LibraryReadAdapter`；模块不会拼接固定映射 token、不会把 Cookie 或票据放进请求计划，也不会把完整 URL 传到上层。

| 逻辑操作 | HTTP 方法 | 相对路径 | 成功响应 |
| --- | --- | --- | --- |
| 目录树 | GET | `/api.php/areas/1/tree/1` | `data.list` 是区域数组 |
| 区域子节点 | GET | `/api.php/areas/{area_id}` | `data.list.childArea` 是区域数组 |
| 指定日期的区域 | GET | `/api.php/areas/{area_id}/date/{YYYY-MM-DD}` | `data.list.childArea` 是区域数组 |
| 开放时段 | GET | `/api.php/areadays/{section_id}` | `data.list` 是时段数组 |
| 座位可用性 | GET | `/api.php/spaces_old` | `data.list` 是座位数组 |
| Socket 状态 | GET | `https://app.cs.tsinghua.edu.cn/api/socket?sectionid={section_id}` | 顶层 JSON 数组 |

座位请求的查询参数名称和大小写与参考协议一致：`area`、`segment`、`day`、`startTime`、`endTime`。区域、分区和时段 ID 必须大于零；日期必须是真实的 `YYYY-MM-DD` 日历日期；时间接受 `HH:MM` 或 `HH:MM:SS`，发送时统一为 `HH:MM`。路径参数不会通过字符串拼接接收未验证的 URL。

实现使用了本地参考实现中的真实调用顺序和字段证据，主要对照：

- [公开仓库的 `library.ts`（提交 `bddda4ec23daba4a579d9802928149dc2f0dffac`）](https://github.com/thu-info-community/thu-info-app/blob/bddda4ec23daba4a579d9802928149dc2f0dffac/packages/thu-info-lib/src/lib/library.ts)；
- [公开仓库的 `strings.ts`（提交 `bddda4ec23daba4a579d9802928149dc2f0dffac`）](https://github.com/thu-info-community/thu-info-app/blob/bddda4ec23daba4a579d9802928149dc2f0dffac/packages/thu-info-lib/src/constants/strings.ts)；
- `docs/campus-services-audit.md` 的 Library 章节。

参考实现的行为只用于核对路由和响应结构。没有复制其代码、fixture、mock、选择器或资源。

## Cookie 会话边界

运行时应使用：

```text
LibraryReadAdapter::try_with_transport(library_roaming_url, identity_transport.clone())
```

其中 `identity_transport` 已经完成统一认证和 INFO 的 WebVPN 交接。`CampusHttpTransport::clone` 共享底层 Cookie jar，因此 INFO/WebVPN 会话中的 Cookie 会被送到图书馆映射目录的每一次 GET 请求。适配器不会新建一个“看起来已登录”的假会话，也不会把服务 URL、Cookie、CSRF、票据或 HTML 放进 DTO。

`LibraryReadAdapter::new(LibraryAdapterConfig)` 是一个会创建全新 Cookie jar 的低层入口，适合隔离测试或调用方明确承担独立服务认证的场景。它不会复用 INFO 会话、不会代替统一认证，也不会自动完成 INFO 交接；主运行时必须使用 `try_with_transport`，因此不会把一个新建的空 Cookie jar 当作已登录状态。

传入的交接 URL必须是无用户名、无密码、无 query、无 fragment 的 HTTP(S) URL。若它仍然指向已返回的 `/home/web/f_second` 页面，适配器会去掉这个已知页面后缀，恢复到映射目录，再追加上述相对 API 路径。映射 host、长 token 和其具体部署形式始终是不透明值。

座位库存请求的最终 URL 和未跟随的 `Location` 都必须继续位于传入的 opaque mapping 目录下；
同 origin 的 `/login` 或其他 mapping 之外路径不会因为返回了合法 JSON 就被接受。根路径
作为隔离测试配置时代表没有可约束的 mapping 目录，生产运行时应传入 INFO handoff 返回的
非根 mapping URL。Socket 请求使用独立的 `app.cs.tsinghua.edu.cn` origin；它仍然复用同一个
transport Cookie jar，但按自己的 origin、路径和查询参数单独校验，不能用座位接口的 JSON
包络替代 Socket 响应证明。

## 会话过期和响应分类

请求执行先保留 HTTP 状态、最终 URL、Content-Type 和正文，然后在正文离开 Rust 前完成分类：

1. 最终 URL 命中登录路径、HTTP 401/403，或者正文包含统一认证表单/明确的过期登录标志时，返回 `LibraryAdapterError::SessionExpired`；共享 transport 拦截的跨源或不安全跳转也会检查 `Location`，目标是登录路径时同样归类为会话过期；
2. 跨源最终 URL 或跨源 `Location` 返回 `LibraryAdapterError::UnexpectedOrigin`（跨源目标明确是统一认证登录页时仍返回 `SessionExpired`）；其他非 2xx 响应返回 `LibraryAdapterError::HttpStatus`，错误中只保留状态码；
3. 同 origin 但离开 opaque mapping 的最终 URL 或 `Location` 返回 `LibraryAdapterError::UnexpectedPath`；
4. 2xx 的 HTML 登录页或部署页面分别返回 `SessionExpired` 或 `UnexpectedDeployment`；
5. 只有通过上述检查的正文才进入 JSON 结构解析。

登录识别支持 HTTP 200 的 WebVPN 登录页、同源 redirect 后的登录页、统一认证表单字段，以及明确的 `session expired`、`login required`、`请先登录` 等响应标志。不会因为普通 JSON 中出现一个宽泛的 `auth` 字样就把业务数据判成登录页。

所有解析错误都不保留响应正文。`LibraryReadParseError` 的分类如下：

| 错误 | 含义 |
| --- | --- |
| `LoginHtml` | 直接调用纯解析器时识别到登录/过期页面 |
| `UnexpectedHtml` | 不是登录页的 HTML 或维护页 |
| `EmptyBody` | 200/其他成功响应没有正文 |
| `MalformedJson` | 正文不是合法 JSON |
| `InvalidRoot` / `InvalidEnvelope` | 根对象或 `data` 不是要求的对象形状 |
| `MissingData` | 缺少 `data`、`data.list` 或区域包装器要求的 `childArea` |
| `InvalidCollection` | `data.list` 或 `childArea` 不是对应数组 |
| `InvalidRecord` | 某条记录缺字段、类型错误、文本为空、日期/时间无效或计数不一致 |

## 解析和空结果语义

参考服务的座位接口成功包络是 JSON 对象中的 `data.list`，实现保持这一层级，不把任意 JSON 或 HTTP 200 当成成功。Socket 接口的成功形状是顶层数组，两个接口都必须分别通过自己的 route 和 parser：

- `data.list: []` 是成功的空目录、空开放时段或空座位列表，返回对应 DTO 的空 `Vec`；
- 区域接口的 `data.list: {"childArea": []}` 也是成功的空子区域结果；
- Socket 明确返回 `[]` 是成功的空 Socket 结果；组合入口会把每个座位的 `socket_status` 设为 `unknown`，不会推断为可用或不可用；
- 缺少 `data.list`、把数组换成对象、把对象换成数组，都会产生结构错误；
- Socket 返回对象、错误 envelope、登录 HTML、malformed JSON 或错误状态字符串都会直接失败；Socket 请求失败不会被降级为空数组；
- 登录 HTML、维护 HTML、空正文和 malformed JSON 都不会被转换成空列表。

区域节点要求正整数 `id` 和非空 `name`。参考字段 `nameMerge`、`enname`、`ennameMerge`、`isValid`、`TotalCount`、`UnavailableSpace`、`point_x2` 和 `point_y2` 按实际出现情况保留。只有 `TotalCount` 和 `UnavailableSpace` 同时存在且后者不大于前者时，才计算 `available_count`；否则缺字段保留为未知，矛盾计数报告为记录错误。

开放时段要求真实日期、`startTime`、`endTime` 和正整数 `id`。服务常把时间放在 `{"date":"YYYY-MM-DD HH:MM:SS"}` 对象中，解析器也接受同字段的已展开时间字符串，并统一输出 `HH:MM`。

座位要求正整数 `id`、非空 `name`、整数 `status` 和整数 `area_type`。`status == 1` 只被映射为当前记录的 `is_valid`；`area_type` 继续作为不透明的内部数值。实现没有凭空给 `area_type` 或 status 其他数值赋予业务含义。

`read_seat_availability_with_socket` 先读取座位库存，再读取 `sectionid=area_id` 的 Socket
列表，并按 `seatId` 合并。已有 Socket 记录保留 `available`、`unavailable` 或 `unknown`；
缺少记录和明确的空数组都映射为 `unknown`。`read_seat_availability_with_app_socket` 使用
观察到的直接 Socket origin，contract test 则把相同接口映射到本地 HTTP origin，验证两个
GET、查询参数、Cookie 复用和失败传播。

## 明确未纳入本切片的能力

以下能力没有在本文件中实现，也不应由图书馆读服务的成功状态推断出来：

- 座位预约、取消预约和预约记录；
- 图书检索、图书详情、借阅账户、借阅记录和费用；
- CAB 房间预约系统；
- 任何写请求、access token 提取或支付流程。

这些服务有不同的路由、会话或写入语义。当前切片广告并验证上述五个 WebVPN GET 路径和一个独立 Socket GET；没有证据的能力继续保持未配置，不用空列表或“已登录”状态掩盖未实现协议。Socket 的产品 action 通过 `CampusRuntime::load_library_socket_status`、FRB 的 `LibrarySocketStatusesDto`、`CampusReadRuntimeGateway.loadLibrarySocketStatus` 和 macOS 的 `librarySocketStatus` route 接通；它只在 Rust parser 返回成功后进入 UI。

## 验证

`rust/src/library_read.rs` 内的测试使用本文件拥有的本地 HTTP server 驱动真正的 reqwest GET 请求，覆盖：

- 六个实际读路径和座位查询参数的编码；
- 从已有 transport 注入的 Cookie 在连续请求中的复用；
- `/home/web/f_second` 后缀归一化；
- 同源 redirect、被 transport 拦截的跨源/不安全 `Location` 到登录页，以及 HTTP 200/401/403 登录页；
- 同 origin 但离开 opaque mapping 后仍返回 JSON 的响应；
- 普通 HTTP 错误与登录错误的区分；
- 目录、时段、座位的空成功结果；
- Socket 顶层数组、Socket 空结果、按 `seatId` 合并和 Socket 错误传播；
- `childArea`、日期对象、字符串数字、BOM JSON、缺字段和错误类型；
- 错误 Debug 不泄露响应正文。

运行命令：

```text
cargo test --manifest-path rust/Cargo.toml --locked --offline library_read
rustfmt --edition 2024 --check rust/src/library_read.rs
```

这些测试证明请求执行器、Cookie 边界、分类器和解析器的行为；它们不把本地 fixture 当作当前校园服务器可达性的证明。当前工作区没有在该文档或测试中保存账号、密码、验证码、Cookie、ticket 或原始线上 HTML。
