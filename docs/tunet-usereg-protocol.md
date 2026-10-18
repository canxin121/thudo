# TUNet 与 USEREG 协议边界

核验日期：2026-09-12（Asia/Singapore）。本文只描述 Rust 垂直切片中的 TUNet/srun 和 USEREG 行为。它记录的是请求/响应契约和证据边界，不把 fixture 当作真实账号或当前服务器可用性的证明。

## 证据和取舍

本切片以当前公开清华 Portal 页面及其 Portal.js 行为为 TUNet 的主证据，并用近期公开 Rust 实现 [Berrysoft/tunet-rust@9727f206](https://github.com/Berrysoft/tunet-rust/tree/9727f20667c4a54ff8d93a766f3b14b0fa73971a) 的 profile、状态解码和错误分层交叉检查。两者在密码摘要输入顺序上存在差异，因此只采用当前 Portal.js 已核对的 `srun_bx1` 路径；Berrysoft 实现中的其他 HMAC 变体不作为静默回退。

USEREG 的路由和字段以当前公开 [`thu-info-app@bddda4e`](https://github.com/thu-info-community/thu-info-app/tree/bddda4ec23daba4a579d9802928149dc2f0dffac) 网络自助实现的行为为交叉证据；该 HEAD 在本次审计中重新读取了 `network.ts` 和 `strings.ts`。该仓库当前为 BSL 1.1，Shuimuli 只按行为重写，没有复制实现、fixture、Cookie 或响应正文。公开源码能证明请求形状和页面标记，但不能证明 2026-09-12 的生产服务、特定账号或短信通道一定成功。

任何线上验证都应只保留脱敏的 method、路径、状态码、Content-Type、响应分类和字段存在性。Cookie、密码、验证码、CSRF、challenge、ticket、RSA 密文、图片正文和完整个人网络信息不得进入日志、错误值、fixture 或文档。

## TUNet/srun

### 当前 profile

当前 profile 是 HTTPS GET 入口：

| 操作 | 路由 | method | 当前参数/响应形态 |
| --- | --- | --- | --- |
| challenge | `https://auth4.tsinghua.edu.cn/cgi-bin/get_challenge` 或 `https://auth6.tsinghua.edu.cn/cgi-bin/get_challenge` | GET | `username`、请求 IP、`callback`；JSON 或 JSONP |
| login | `/cgi-bin/srun_portal` | GET（当前 profile） | `action=login`、用户名、SRun 派生字段、`os=Mac OS`、`name=Macintosh`、`n=200`、`type=1`、`double_stack=0`、`callback`、`ac_id`、IP；JSON/JSONP/逗号状态由部署决定 |
| status | `/cgi-bin/rad_user_info` | GET | callback、IP；JSON/JSONP/逗号状态 |
| logout | `/cgi-bin/srun_portal` | GET（当前 profile） | `action=logout`、用户名、`callback`、`ac_id`、IP；状态响应 |

auth4 只接受 IPv4 地址，默认 host 为 `auth4.tsinghua.edu.cn`；auth6 只接受 IPv6 地址，默认 host 为 `auth6.tsinghua.edu.cn`。auth6 不是把 auth4 的地址字符串换成 IPv6 就结束：profile 会在构造和请求计划阶段检查 IP family。Android/旧部署可能出现 HTTP 或 POST 变体，当前 profile 不会自动猜测；必须通过显式 override 和独立的部署证据启用。

Rust 的当前 profile 仍固定为 HTTPS。`HttpsEndpoint::http` 只允许调用方为已经核验的旧/Android 部署或脱敏 fixture 显式选择 HTTP；网络失败不会自动降级到 HTTP，HTTP override 也不会改变默认生产 profile。

当前两个 host 都使用 `ac_id=1`。host 选择网络地址族，不推导出另一个 `ac_id`。请求 callback 固定为合法且可校验的 `shuimuliChallenge`、`shuimuliPortal`、`shuimuliStatus`；解析时会检查 callback 名称，callback 不匹配会归为协议解码错误。

`double_stack=0` 是当前桌面 Portal.js 请求形状的一部分，但不进入 checksum 拼接串，因为当前公开 JavaScript 的 checksum 输入没有这个字段。重复参数、profile 固定参数与调用方参数冲突、缺失 IP/`ac_id` 和错误地址族均在请求发送前失败。

### challenge proof

`get_challenge` 的成功必须同时满足：

1. HTTP transport 成功并返回非空文本；
2. JSON 或期望 callback 包裹的 JSONP 能严格解码，允许一个尾随分号；
3. payload 是对象，`error` 明确为 `ok` 或 `success`；
4. `ecode` 存在且非零时拒绝；
5. `challenge` 是非空字符串。

只有 HTTP 200、带有 challenge 但 `error` 为失败、缺失 `error`、空 challenge 或错误 callback 都不会产生可用 challenge。错误分别落到 transport、JSON/JSONP 解码、challenge rejection、字段缺失或不支持变体，避免把普通错误页当成登录准备成功。

### `srun_bx1` 摘要边界

当前 Rust 只在 profile 明确为 `CandidateHmacMd5Hex` 时计算登录材料：

- `password={MD5}` 后接小写十六进制的 HMAC-MD5，key 是 challenge token，message 是明文密码；
- `info={SRBX1}` 后接以 challenge token 为 xencode key 的结果；xencode 按 JavaScript UTF-16 code unit 处理，随后使用当前 SRun 自定义 Base64 alphabet；
- `chksum` 是以 challenge token 分隔的固定字段串的 SHA-1：username、password digest、`ac_id`、IP、`n`、`type` 和 info 按当前 Portal.js 顺序参与；`double_stack` 不参与；
- `n=200`、`type=1` 和 `enc_ver=srun_bx1` 属于当前实现的固定 profile。

当前桌面 Portal.js 还会发送 `os=Mac OS` 和 `name=Macintosh`。这两个值描述客户端环境，随登录请求发送但不进入 checksum 拼接串；缺失它们会使请求形状偏离当前 macOS 页面。

generic outer-digest 接口只接受调用方已经计算好的、且 scheme 与 profile 完全一致的 wire value。未解析的 digest、历史候选或与 profile 不匹配的值会显式报错，不能自动重试另一个算法。密码、challenge 和派生字段的 `Debug` 输出均脱敏。

### status、online 和 offline proof

状态解码器保留三种协议形态：普通 JSON、严格 callback JSONP、保留所有字段（包括尾随空字段）的逗号响应。普通 JSON/JSONP 的 `error=ok|success` 只说明 portal 接受并处理了请求；逗号首字段的 `ok|success` 也只是正面信号。未知非空 error 归为负面，缺失或非字符串 error 归为未知。

在线证明还必须来自明确的在线字段：当前 `rad_user_info` 优先接受明确的 `online`、`is_online`、`isOnline` 或 `onlineStatus`；当前 auth4/auth6 没有 boolean 时，非空 `online_ip` 或 `online_ip6` 证明在线，`online_device_total=0` 且至少有明确为空/未指定的地址字段证明离线。地址、布尔值和设备总数互相矛盾或类型错误时保持未知。只有 HTTP 200、`error=ok`、未知字段或逗号首字段成功，不能单独证明在线。`TunetClient::status` 在带有请求 IP 时会把返回记录的公开 `online_state` 绑定到该 IP，避免 runtime 直接把另一协议栈的在线地址误报给当前地址；独立的 `parse_status_response` 仍保留未绑定的账户级解析。`status_verified`、`login_with_password_verified` 和 `disconnect_verified` 才是带正面证明的高层操作；裸解析方法只返回分类记录，供调用方处理明确失败或未知状态。

logout 的 CGI 请求仍然要求正面的 portal signal。断开确认随后读取 status：通常接受带 `error=ok` 的明确 offline 字段；对已公开的 SRun 行为，`not_online_error` 只有在同一响应同时给出 `online_device_total=0` 和目标地址为空/未指定（或无地址矛盾的显式 offline）时才是狭窄的负面 offline proof。任意其他错误、缺失计数、malformed 地址、空页面或只看到状态码都不报告成功，online proof 也不会接受这个负面 token。

## USEREG

### 路由和 method

默认 `UseregProfile` 的请求计划如下：

| 操作 | 路由 | method | 证明/用途 |
| --- | --- | --- | --- |
| captcha refresh | `/site/captcha?refresh=1` | GET | 成功 HTTP response 还必须是 JSON object，含整数 `hash1`、整数 `hash2` 和非空 `url` |
| captcha image | `/site/captcha?_=...` | GET | 同一 Cookie jar 获取图片 |
| login page | `/login` | GET | 取得 Cookie、表单 CSRF、meta CSRF 和 RSA 公钥 |
| user validation | `/site/validate-user` | POST | `X-CSRF-Token` + `LoginForm[...]`，JSON 的 boolean `success` |
| login | `/login` | POST | `_csrf-8800` + `LoginForm[...]`，随后必须 GET `/home` |
| home | `/home` | GET | 认证 session、设备表、余额表和 CSRF 的页面 proof |
| account | `/users` | GET | `w0` 账户表和用户组字段 |
| allowed device count | `/user/online-num` | GET | marker 后的明确整数 |
| disconnect | `/home/delete?id=...&user_mac=...` | POST | CSRF、`w5-success-0`，再 GET `/home` 复查 |
| certification | `/certification` | POST | `w0-success-0` 后必须重新 GET `/home`，并在设备表中确认提交 IP；否则保持未确认 |

表中的请求计划只负责构造 method、路径、headers、query 和 form：`TunetClient::plan_*`、`UseregProfile::*_request`、`UseregClient::*_request_plan` 以及 adapter 的 `*_request_plan` 不会发 HTTP，也不会返回业务成功。runtime 可达的 TUNet 登录、状态和断开路径分别调用 Rust client 的实际 async 执行方法；USEREG 登录、验证码、账户、余额、设备读取和设备断开调用 adapter 的实际执行方法。adapter 内部使用 request plan 只是为了在统一的 Cookie-aware transport 上构造请求，后续仍必须检查同源、路由、Content-Type、响应结构和状态 proof。

USEREG 的 form namespace 与 TUNet 完全独立。登录验证使用 `LoginForm[username]`、RSA 加密后的 `LoginForm[password]` 和 `LoginForm[verifyCode]`，meta CSRF 只放 `X-CSRF-Token`，不伪造为表单 `_csrf-8800`。最终登录使用页面 hidden `_csrf-8800`、用户名、同样的 RSA wire password、verify code 和可选 SMS code。密码不会以明文进入 request body。

### Cookie、CSRF 和登录 proof

所有步骤使用同一个 `CampusHttpTransport` 的 Cookie jar。登录页 GET 设置的 session cookie 必须出现在 validation、login 和后续 home GET；验证码 refresh 设置的 cookie 必须出现在图片 GET。跨 WebVPN mapping prefix 的 URL 解析保留已配置的 path 前缀，并限制在同一 origin；自定义路由会拒绝 raw/percent-encoded 的 `.`、`..`、斜杠和反斜杠路径段，避免越出映射目录。

登录页只有在同时找到可用 hidden `_csrf-8800`、非空 meta `csrf-token` 和受支持 RSA public key 时才可继续。validation 响应必须是成功 HTTP response 且包含 boolean `success`；缺失该字段、非法 JSON、验证码失败、凭据失败、session 过期和其他 rejection 都有独立分类。

最终 POST 的 200、最终 URL 为 `/login`、成功文案或一个非空页面都不证明登录成功。完整的 `w1-container`、`w3-container` 和 `_csrf-8800` 仍可作为 home proof；若成功 HTML 跳转后的 `/home` 只呈现部分业务区，则在同一 Cookie jar 上读取精确 `/users` 页面，并要求其中账号与本次网络自助账号完全一致，才建立服务会话。明确登录页、过期页、失败页、非 HTML、HTTP 非成功、未知路径和账号不符均不能被放宽为成功；最终 POST 不会重放。

### captcha、账户、余额和设备 proof

验证码刷新和图片是两个独立 proof。刷新响应必须是同源成功 JSON object，含整数 `hash1`、`hash2` 和非空 `url`；空 body、HTML、malformed JSON、缺字段或类型错误即使 HTTP 200 也会失败。之后的图片响应还必须是同源成功 response、非空 body、`image/*` Content-Type 且不超过大小上限。HTML 登录页、缺失或非图片 Content-Type 均归为验证码响应错误，不会把 HTTP 200 当作图片成功。

已建立账号绑定的服务会话读取设备时，`/home` 必须是同源预期路径的成功 HTML 且不是登录页。只读设备和余额各自解析自己的业务区，不要求无关表格或写操作的 CSRF；`w1-container` 缺失、没有 table、带设备 id 的行字段不足、设备 id 非数字、非空 IP 不是对应的 IPv4/IPv6 地址或关键字段为空，均为 `DeviceDataUnavailable`。存在完整 table 且没有任何数据行才表示服务器明确返回空设备列表；缺失 table 绝不转换成空列表。widget 查找允许其外层有多层 `<div>`，但不会读取脚本或注释中的伪造节点。

余额读取要求 `w3-container`、有效 table row 和五个非空字段。缺失或残缺页面为 `BalanceDataUnavailable`，不会产生默认余额。

账户读取先证明 home，再读取 `/users`。响应必须是同源成功 HTML、不是登录页、含 `w0` table，用户名和用户组不能为空；home 的账户状态 marker 必须存在且有非空文本；`/user/online-num` 必须是预期同源 HTML，并在指定 marker 后解析出唯一的非负整数。字段缺失、非 HTML、登录失效、HTML 200 空壳、无关整数、负数和默认空值都不能构造账户成功结果。

### disconnect proof

断开顺序固定为：

1. GET `/home`，取得 authenticated home proof、新 `_csrf-8800`，并确认目标 id 与 MAC 已存在于合法设备表；
2. POST `/home/delete`，发送设备 id、MAC 和 CSRF；
3. 要求响应存在真实 `w5-success-0` marker；
4. 用同一 Cookie jar 再 GET `/home`；
5. 重新解析 `w1-container`，确认目标 id 与 MAC 不再出现。

删除页面的成功文案、HTTP 200 或目标行暂时消失但没有合法首页，都不足以报告 `confirmed`。marker 缺失、复查仍有目标设备、复查页面失效或设备表损坏都会返回 `DisconnectNotConfirmed` 或对应数据错误。

## 明确降级项

- 当前切片不把 Android HTTP 变体、旧部署的 POST 变体、未核对的 `ac_id`、未知 digest、未知 callback 或未知 status 字段自动猜测为当前协议；需要新的脱敏 request/response 证据后才能增加 profile。
- USEREG `/certification` 只在显式 `w0-success-0` 且后续 `/home` 设备表确认提交 IP 时报告成功；缺少任一证据都保持 `CertificationNotConfirmed`，不能把响应文案或 HTTP 200 当作成功。
- 账户页字段位置、余额五列和设备行结构来自公开实现与当前 fixture 的交叉证据；部署若改变 HTML layout，适配器会返回数据不可用，而不是默认值或空结果。
- 本地 HTTP server 测试只证明 Cookie、请求体、CSRF、RSA wire password、后续首页和断开复查在脱敏 fixture 下真实复用；它不证明真实校园网、短信发送、账号密码或线上验证码成功。
