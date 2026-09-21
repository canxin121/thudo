# 门户通过后的业务读取：参考库对照与修复

项目：`/Volumes/Rc20/Projects/thyou`。

## 本轮真实证据

用户提供的实际运行目录：

```text
.local/backend-check/run-20260918T115602Z-2473b14d73e54607a7d761b917ca625d/
```

该轮 9 项通过、4 项按配置跳过，共 47 次 HTTP 请求。主认证、WebVPN/INFO 门户证明、INFO 列表和搜索、图书馆目录及校园卡会话等已取得实际证据。本轮不重写已成功的门户链，不把依赖阻塞当成已发起接口失败。

| 失败项 | 原日志可确认的事实 |
|---|---|
| Learn 会话 | 一次无目标票据的 GET 返回 401，尚未读取课程首页证明 |
| INFO 详情 | CSRF 和详情请求均返回 200，失败在解析阶段 |
| 图书馆时段 | 目录返回的是 10 个馆，验收器直接把其中一个馆 ID 用于时段请求 |
| 教室 | 只执行了 CSRF 与 INFO 漫游 URL 查询，没有消费目标站跳转 |
| 电费 | 仅执行了一次余额页读取，尚无电费目标的独立 Identity roam |
| 校园卡账户/交易 | 各一次 POST 返回 200，失败在外层 envelope 识别 |
| TUNet | 服务返回的在线地址与当前查询地址不一致，不能证明本机在线 |

原始正文没有保存，因此无法从旧报告反推出校园卡原始 envelope 的每个键或 INFO 正文的具体内容。以下兼容性修复均以本地参考实现和合成回归复现为依据；并不声称已替用户完成新的线上验证。原报告与事件文件保持原样并校验 SHA-256。

## 阅读与离线执行的参考

主要参考是 `/Volumes/Rc20/Projects/thu_reference/thu-info-app`，固定提交 `1dd651b331d2401caa016e141ad12d00ca5375e6`。

阅读了 `packages/thu-info-lib/src/lib/core.ts`、`card.ts`、`news.ts`、`library.ts`、`basics.ts`、`dorm.ts` 和 `constants/strings.ts`。同时对照 `thu-learn-lib/src/urls.ts` / `index.ts` 的目标登录、票据消费和课程首页 CSRF 流程。

电费的直接主机 `myhome.tsinghua.edu.cn` 还核对了本地 `thuservices/misc/TsinghuaElectricityBillChecker.py` 的读取路径。只使用其主机证据，没有照搬旧版向 HTTP 页面发送明文密码的实现；本次仍向 HTTPS Identity 提交 SM2 编码凭据。

本轮实际离线执行了参考库的 `fetchWithParse`、`getLibraryList`、`getLibraryFloorList` 和 `getLibrarySectionList`。网络函数替换为固定合成响应，AES 原语用 Node 自带 AES-128-ECB/PKCS7 适配；5 组独立加密向量和 3 步层级读取序列已保存。没有安装/运行参考 App，也没有提交真实账号。测试向量在 `rust/src/business_card_reference_fixtures.json`，来源与执行记录在审计目录。

还对参考 `core.ts` 的实际 `roam("id", 电费目标)` 和二次认证函数执行了离线控制流核验：7 次合成操作到达固定的 myhome/OAuth URI。DOM 和 SM2 在这份 oracle 中为受控桩，仅证明步骤与参数形状；真实加密和请求行为由独立 Rust fixture 检查，不把桩执行称为现网登录成功。

## 修复一：校园卡外层不一定有 success

参考 `card.ts::fetchWithParse` 的行为是：明确的明文成功分支取 `resultData`；否则从 `data` 的前 16 字符取密钥、其余部分解密，再要求**内层** `success === true`。

旧代码在尝试解密前就要求外层有布尔 `success`，因此 `{"data":"..."}` 会被错误拒绝为 `card_read_envelope`。现在支持外层 success 缺省、null、false 或整数零的加密传输形式，同时仍要求完整密文、合法 AES/PKCS7 和严格的内层布尔成功。

没有 success 的普通 `resultData` 不会直接被接受；内层明确失败、损坏密文、账号不匹配和格式错误仍然失败。前轮精确的整数分解析继续保留，账户余额和交易差额不经过 f64 舍入。

测试既覆盖私有解密入口，也通过完整 `CampusCardClient` 依次读取加密会话、账户和交易，确认只发出三个预期 POST，并保留账号绑定和日期窗口约束。

## 修复二：新闻正文不是 URL 编码参数

参考 `news.ts` 对标题和正文使用 HTML 实体解码，而不是 `decodeURIComponent`。旧 Rust 会对整个字段进行百分号解码，导致 `100%`、`50% off`、`%AB` 等合法内容解析失败，或改写正文内链接的 `%2F`。

现在详情标题/正文仅按既有 HTML 实体规则处理，保留字面百分号和嵌入 URL 的编码。正文非空、HTML 格式、控制字符、返回文章 ID 绑定等检查不被跳过。此次变化只针对详情字段，没有借机重写已经通过的列表/搜索解析器。

另外，参考 `getNewsDetail` 使用列表返回的真实文章链接，然后从页面中解析实际 `xxid`；列表行的 `xxid` 不应无条件代替详情入口。终端样本现在使用 `item.link`。为保持现有 Flutter 高层 API，Rust runtime 还维护当前账号的有界 ID→链接映射，列表/搜索后点击原 ID 也可走同一条真实链接路径。

这份映射只在内存中，累积条数越过 512 的阈值时丢弃旧批次、保留当前页；账号变化、INFO 失效和退出登录时也会清空。不写持久化文件或日志。同页相同 ID 对应矛盾链接会明确拒绝，不能任意取一条。实际详情页返回的 ID 仍须与该页解析出的 ID 一致。

## 修复三：学堂需要目标站 handoff，不是空 ticket 入口

原主认证完成的是 WebVPN/Identity，不代表已经获得 Learn 的业务会话。无 Identity 服务票据时直接 GET Learn 的 `j_spring_security_thauth_roaming_entry`，不能替代目标漫游，实际已经返回 401。

现在保留原来“确有可消费 Learn 票据”的路径；没有票据时，按 THUInfo 的默认漫游方式使用 INFO selector：

```text
3E401364BDD7AEA7EBF1EDE3F15ED4B7
```

通过当前账号已证明的 INFO 会话取目标 URL，把 Learn 直连 URL 转成固定 WebVPN 映射，并实际消费一次。之后单独读取课程首页，验证其 route、有效状态和 Learn CSRF，再将证据绑定到当前 Identity 用户。

不会把门户 CSRF 当成 Learn CSRF，不发送无票据入口碰运气，也不在失败后循环重登。失败仅撤销 Learn，不撤销已经证明的 INFO/Identity。终端学期和课程接口继续使用建立后的同一 Learn client 和最新 CSRF。

## 修复四：教室需要映射并消费 INFO 返回的直连 URL

参考 `core.ts` 的 default roam 会对 `roamingurl` 调用 `parseUrl`，不是直接把校内直连 URL 当成 WebVPN URL。旧实现把该地址交给只允许 WebVPN origin 的探测器，于是查询完 INFO 就停止。

现在对已知 selector 明确绑定允许的主机、协议和固定映射：教室为 `zhjw.cic.tsinghua.edu.cn` 的 HTTP 映射，Learn 为其 HTTPS 映射。其他主机、异常端口、user-info、fragment、路径逃逸及同域错误映射不被接受；没有从响应内容学习新的主机白名单。

映射后的目标会实际请求一次，Cookie 仍由共享 transport 管理。随后教室适配器只取已确认映射的根路径，不把已消费的 `ticket` 或其他 handoff query 继续当成 adapter 配置。最后独立读取楼栋页并解析目录，这才构成教室业务证明。

参考 `uFetch` 允许 200/201 的空 handoff 正文，所以附加漫游的完成不再要求必须有 HTML。这里返回的只是导航结果，不是业务权限；新增负向测试确认空 handoff 加无 CSRF 的课程页仍然失败。明确登录页、错误来源、路径和状态继续拒绝。

## 修复五：图书馆馆、楼层与分区 ID 不可混用

参考代码的只读层级是：

```text
/areas/1/tree/1                 返回馆列表
/areas/<libraryId>              返回楼层
/areas/<floorId>/date/<日期>     返回该日分区
/areadays/<sectionId>           返回可预约时段
```

验收器现在按上述顺序，用真实返回的第一个有效馆、楼层和分区作为有限样本，不再把“馆目录中的叶子”误当成座位分区。时段与后续座位请求使用解析出的真实分区 ID。没有可用节点时明确跳过，不编造编号，也不自动遍历/重查所有场馆。

本次修改的是终端验收器的样本选择和底层错误分类。现有 Flutter 接口没有新增楼层/分区选择方法，调用底层时段 API 时仍须传真实分区 ID；不宣称已经在前端新增完整的图书馆层级交互。

图书馆错误现在保留固定的网络、HTTP、来源、数据 envelope、集合、时段记录、冲突 ID 等代码，不再所有情况都落入 `library_unavailable`，也不把非法响应当空列表。

## 修复六：电费目标具有独立的 Identity roam

参考 `dorm.ts` 的电费读接口使用 `id` 策略和目标：

```text
0a993de7e533cd43a594459abdcab27d/1
```

旧 runtime 只有余额页 GET，未执行该目标会话建立。现在先尝试真实余额读取：成功则保存该次解析值与 proof，不重复查询。只有明确的登录/会话失效才进入一次独立电费认证；HTTP 503、网络错误、非登录模板或解析错误不触发密码提交。

独立认证使用现有 Identity client、页面公钥、五字段 SM2 请求和共享 Cookie transport。若服务要求二次认证，新增的 `Electricity` 目标交给现有终端/Flutter 验证码流程，用户自行选择方式并确认发送。不会自动发码、重复提交密码，或失败后改为普通门户认证。

验证码完成后只接受该目标的明确 handoff，按参考 `getWebVPNUrl` 的原始 URI 表示进入固定 myhome/OAuth/WebVPN 边界；链路 GET 有界、检测循环，禁止其他来源、映射和 query authority 覆盖。导航成功后仍须重新读取并解析电费余额，只有实际数据证明通过才标记服务可用。

电费失败只清理电费适配器和证明，保留 INFO 与 Identity。取消/失败后的验证码不能重放。此次没有实现充值、缴费、修改房间或密码等业务写操作。

## TUNet 地址冲突仍如实保留

本轮没有修改 IP 选择、代理、VPN、校园网连接或本机路由。`tunet_address_mismatch` 表示返回在线地址与请求地址冲突，不因其他服务已经登录就变成成功；不采用响应中的 IP 冒充本机证明，也不自动登录/断开校园网。

## 日志与验证

新 `business_read_failure` 事件只携带固定 service、business_stage 和 reason 代码。新闻、INFO handoff、图书馆、电费保留具体阶段；原始正文、账户、卡号、金额、Cookie、ticket、CSRF 和动态字段内容不进入日志。

本轮 27 项新增回归全部通过。原有 336 条 passed 台账逐项保持不变，没有重复执行；累计 363 passed 是台账，不是本轮重新跑了全量测试。新增用例包括完整本地 handoff 链、独立 AES 向量、账号/CSRF/金额/日期证明、只读请求次数、密码不出现在请求明文、二次认证不自动发送或重放，以及日志隐私。

部分中间失败属于新增测试的 fixture 前置条件或编辑位置错误，例如图书馆 fixture 缺少 Identity 证明、新闻列表 fixture 的 `yxzd` 类型、清理旧 helper 时误包含公共 helper。这些均在编译/回归阶段发现并纠正，未启动旧二进制或真实请求，不计作原产品缺陷数量。日志中保留每次真实执行结果。

完整终端程序已通过启动器实际重建，`cargo check --offline --locked --all-targets --features terminal-check` 通过；保留既有未使用代码警告，没有宣称零警告。参考仓库、原始真实日志/报告、Flutter/Dart、生成桥接与 Cargo 依赖保持不变。

审计目录：`.local/business-read-alignment-20260918/`。其中 `source-verification.json`、`source-changes.patch`、各测试日志和 `reference-contracts.json` 记录精确变更与证据。原生构建/安装结果以 `native-build-result.json`、`native-integration.json`、`verification-summary.json` 为准。

修复后的原生框架已经安装到 `build/macos/Build/Products/Debug/thyou.app`，状态为 `installed_and_verified`。原有 3,713 个非 Rust 导出保留，FRB 哈希 `-189388060` 一致，整个 App 的 deep/strict 签名校验通过。Flutter kernel、Dart 动态库和 Flutter 引擎摘要均不变，旧 framework、主可执行文件和签名资源保留备份。

本机原生构建沿用 macOS 12.0 的命令行覆盖参数，没有修改全局 Xcode。此次用一个受监控的构建进程完成，最终退出码为 0，没有重叠启动第二个编译。既有 Xcode/CoreSimulator 组件警告保留在构建日志，不作为校园业务成功或失败的证据。

## 下一次用户手动验收

只运行修复相关项及必要依赖的命令：

```bash
cd /Volumes/Rc20/Projects/thyou && ./backend-check.command --case learn_courses --case info_detail --case library_day_segments --case classroom_session --case electricity_session --case campus_card_account --case campus_card_transactions
```

该计划共 15 项，不测试 TUNet，不再额外执行已通过的搜索/插座等无关项。由于是新进程，必要的统一认证/门户与服务认证仍由用户完成，不能拿旧报告代替新会话证明。电费目标也可能要求独立验证码，属于参考库的分阶段认证，不是自动重试同一次登录。

本轮没有使用真实账号重新登录，没有调用校园接口或启动 App。源码与本地 fixture 通过不等于现网已经全部恢复；新的真实报告才是下一步的验收依据。密码和验证码只在自己的终端输入，不发送到聊天。
