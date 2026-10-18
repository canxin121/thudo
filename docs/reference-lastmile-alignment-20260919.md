# 剩余业务接口：参考行为对齐与验证记录

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

项目：`/Volumes/Rc20/Projects/shuimuli`。

## 实际运行与证据边界

对应用户运行：`.local/backend-check/run-20260918T165940Z-fccb47b50f1d48ef8fa26220ded4468f/`。该轮 10 项通过、4 项跳过，共 66 次 HTTP 请求。校园卡会话和 38 条交易已经取得实际通过记录；本轮没有重新实现或重放这些成功链路。

| 剩余失败 | 原脱敏日志实际能证明的内容 |
|---|---|
| Learn | INFO 漫游和目标入口完成，但课程首页 GET 返回 404 |
| INFO 详情 | 两次 302 后，被通用的 WebVPN 映射隔离边界阻止 |
| 图书馆 | 真实分区和时段请求均已执行；时段记录解析失败 |
| 教室 | 目标 handoff 成功，楼栋页 HTTP 200，之后未得到业务证明 |
| 电费 | 服务要求二次认证；验证码验证与回调读取后，没有提取到允许的电费目标 |
| 校园卡账户 | HTTP 200，字段类型解析失败；此前日期字段诊断只显示 other_field |
| TUNet | 服务返回地址与本机查询地址不一致，不能证明本机在线 |

原报告和事件日志原样保留，均记录 SHA-256。本轮不保存或读取真实业务原文、密码、验证码、Cookie、ticket、CSRF 或可信设备标识。由于旧日志没有响应正文，无法断言卡日期一定是数值、图书馆时间一定使用 1970 模板、或者电费回调一定为 HTTPS；这些是经参考代码和独立输入复现的具体兼容性缺陷，不等于新的线上验收结果。

## 参考源与可重复执行

THUInfo checkout：`/Volumes/Rc20/Projects/thu_reference/thu-info-app`，固定提交 `1dd651b331d2401caa016e141ad12d00ca5375e6`。核对了 `core.ts`、`news.ts`、`card.ts`、`library.ts`、`basics.ts`、`dorm.ts`、`constants/strings.ts`、`utils/network.ts` 和 `utils/cheerio.ts`，以及 `mocks/news.ts` 中明确的旧新闻映射。

另核对 `thu-learn-lib/src/urls.ts`，因为它和 THUInfo 对学堂首页的写法不同。没有把某一个仓库的路径直接宣称为所有部署唯一正确的路径。

为了避免手写样本再次偏离参考，本轮在隔离审计目录安装参考 yarn.lock 中的 **Cheerio 1.2.0**，禁用了安装脚本。实际执行了参考中的图书馆时段提取、校园卡账户映射、教室目录函数、旧新闻选择器和 `getWebVPNUrl`。网络函数只返回固定合成内容，DOM 使用真正的 Cheerio，而不是自行模拟标签闭合。

执行结果保存为 `rust/src/reference_lastmile_fixtures.json`。参考的 19 条旧新闻策略原样导出为 `rust/src/reference_news_policies.json`。脚本、结果和各参考文件摘要位于 `.local/reference-lastmile-20260919/`。

## 1. Learn 首页只兼容两份参考明确列出的路径

THUInfo `LEARN_HOME_URL` 使用 `/f/wlxt/index/course/student/index`；thu-learn-lib 的 `LEARN_HOMEPAGE` / 学生课程首页使用 `/f/wlxt/index/course/student/`。原实现只接受前者，而实际请求返回了 404。

现在保留原路径优先，不重放目标漫游；仅当该精确首页返回 404/410，才对同角色、同映射的已知目录首页执行一次 GET。两条路径都失败即停止，不遍历猜测地址。401、403、429、服务器错误和网络错误不会触发路径试探。

如果服务器从 index 正常重定向到同角色目录页，接收已经得到的响应，不再次 GET。学生与教师首页不能互相代替，其他路径或其他 WebVPN 映射不构成证明。后续仍要求课程首页自己的 Learn CSRF，并绑定当前用户；不会拿 INFO CSRF 冒充。

日志保留 `learn_home_http`、`learn_home_proof_missing`、`learn_response_path`、`learn_csrf_invalid` 等固定原因，兼容动作记录 `learn_reference_directory_home`。公开错误不含具体 URL 或 Cookie。

## 2. 图书馆时间模板的日期不是预约日

参考 `getLibraryDay` 先用记录的 `day` 选择预约日，再从 `startTime.date` / `endTime.date` 截取时分。PHP 时间对象可以使用固定模板日期，例如：

```json
{"day":"2026-09-19","startTime":{"date":"1970-01-01 08:00:00.000000"}}
```

旧代码额外要求模板日期必须等于 `day`，把上述合法时段拒绝。现在只对嵌套时间对象按参考语义读取时分；记录里的真实 `day` 仍严格校验，用于后续只读座位请求。

非法日历、25:00、错误秒数、尾随垃圾、反向起止时间仍拒绝。普通字符串形式的完整日期时间仍保留日期绑定检查。终端默认查询今日，不能因为今日没有记录就悄悄选用未来日期的时段。

新的固定原因区分 day、startTime、endTime 和 id，避免下一次仍只得到笼统的 `library_segment_record`。不记录实际记录值。

## 3. 校园卡日期字段按 JavaScript Date 的毫秒输入处理

参考 `cardGetInfo` 对生效日期、有效期和最后交易时间使用 `new Date(value)`，允许 JSON 数字表示 Unix 毫秒。旧代码要求这些字段必须是字符串，所以正确的数值日期也触发 `card_read_text`。

现在支持整数毫秒，转换为等价的带 `+08:00` 时区的 RFC3339 文本；测试比较的是时间点的毫秒值，而不是只比较一个看起来像日期的字符串。原来有效的字符串仍保持原样，金额仍是精确整数分。

缺失值、null、布尔值、数组、分数毫秒和不受支持的超范围时间不会变成默认 1970 年。其他字段不会因此允许任意字符串/数值互转。账号绑定及交易日期范围、分页完整性保持。

日志补充 `effective_date`、`valid_until`、`last_transaction_date`，不输出具体日期或其他个人信息。

## 4. 教室页面使用 HTML5 解析，不按 XML 要求闭合

参考使用 Cheerio，能处理浏览器中正常的省略 `</td>`、`</tr>`、`</p>` 等标签。旧手写 DOM 构造器要求严格嵌套闭合，合法旧 HTML 页面也会报 MalformedHtml。

现在使用锁定版本 `scraper 0.27.0`（基于 HTML5 解析）构建只读 DOM，再执行原有业务选择器和记录校验。解析过程不执行脚本、不请求资源；HTML 大小、DOM 深度和元素数有界。

目录中的普通帮助/侧栏链接不是楼栋记录。只有同时提供 classroom/weeknumber 的候选才进入严格路径、方法、编码、周次检查；真实候选的非法数据不会被跳过。重复参数仍失败。

独立周课表测试验证 HTML5 自动补全 tbody 和单元格后，仍保留每间教室精确的 42 个状态，Occupied/Exam/Borrowed/Disabled/Unknown 不会变成 Free。登录表单、空目录、过深文档、错误周次仍被拒绝。

此前的旧标签词法 helper 保留供已有私有测试编译，但生产文档入口不再依赖它。没有为规避 HTML 问题修改 Flutter 或返回假的楼栋目录。

## 5. 新闻详情需要专用的跨发布系统只读导航

通用 transport 禁止从一个 WebVPN 映射自动进入另一个映射，这对业务 POST 和凭据是必要的。参考新闻阅读却会从 INFO 链接跳到明确的旧发布系统。因此本轮没有放宽全局 transport，而是增加仅用于文章文档的受约束 GET 导航。

目的地只接受相同 WebVPN 外层来源，并属于参考 `news.ts`、PDF 常量和指定 mock URL 所列出的 15 个映射。没有“同一个 WebVPN 主机就全允许”的规则。每一跳验证路径与来源，限制 10 次跳转，检测重复地址。

每次请求重新构造 GET，使用既有受约束 Cookie store，不转发 Authorization 或上一跳显式 Cookie header。文章导航参数不能携带 `_csrf` / csrf，也不接受编码控制字符。真正需要 CSRF 的 INFO JSON/PDF 接口仍使用独立的原有请求入口。

跟随到最终发布系统后，用其最终映射验证页面，而不是要求最终页仍留在最初的 INFO 映射。PDF、系统发布信息和旧 HTML 仍须通过各自内容解析，不因完成跳转就标记文章成功。

旧 HTML 的 19 条 DOM 选择策略来自参考文件，不再仅凭 h1/article 等启发式猜测。参考明确没有标题的模板可返回空标题，但仍必须取得匹配选择器的非空正文；不会编造标题或把错误页当正文。正文继续清除活动脚本/事件属性。

有限策略集不代表所有未来新增发布系统都已经支持。未知映射明确报 `info_origin_rejected` / `info_mapping_rejected`，循环和次数上限分别记录，不通过任意来源放行来制造通过。

## 6. 电费保留服务器选定的 HTTP/HTTPS 协议

参考 `getWebVPNUrl` 根据输入的协议选择 http/80 或 https/443。旧电费代码把直接来源固定为 `http://myhome.tsinghua.edu.cn`，因此同一主机的 HTTPS 认证回调无法成为允许目标。

现在仅支持同一精确 myhome 主机的标准 HTTP/HTTPS 默认端口，broker 请求保留原始协议、端口和 opaque query。WebVPN 映射也只允许同一加密主机的对应标准协议，不接受其他主机、非默认端口、userinfo、fragment 或 query authority 覆盖。

认证跳转完成后仍必须读取实际电费余额并取得原有业务证明。没有跳过 MFA，也没有复制验证码、重登或执行充值。当前固定余额读取路径仍以参考常量为准，不能把回调页代替余额证明。

新增回调诊断覆盖原来提前退出但没有日志的分支：来源不符、HTTP 失败、缺少成功标志、明确拒绝和目标缺失。不记录原始 HTML 或链接。旧日志没有具体目标，因此 HTTPS 差异是经参考确认并本地复现的缺陷，但不能断言旧真实回调一定命中了这一分支。

## 构建、依赖和回归证据

本轮新增专门回归覆盖 reference 输出一致性、真实 loopback 请求链路和拒绝边界；最终数量以 `verification-summary.json` 和当前测试清单为准。原有 397 条 passed 台账逐项保留，没有重跑，也没有将它们当成本轮线上验证。

新增 Rust 直接依赖只有锁定的 `scraper =0.27.0`，Cargo.lock 增加 26 个对应包；所有先前已锁定的包版本仍保留，没有借此升级已有 HTTP/认证依赖。官方注册表下载发生在依赖准备阶段，真实校园请求数为零。

终端构建和回归的源码指纹现在包含 `rust/src` 内编译使用的 `.rs` 与 `.json`，以及 Cargo.toml / Cargo.lock；否则只改新闻策略文件会产生相同版本标识。两份指纹函数的独立合成测试已验证 JSON-only 变化可被检测。

当时的终端程序曾以离线计划模式构建；全部 Rust targets、terminal-check feature 和 Python 语法检查已通过，未宣称零警告。原生 App 构建/安装证据在本轮审计目录的 `native-build-result.json`、`native-integration.json`；旧 framework 和签名文件在替换前备份。以上均为历史记录。

Flutter/Dart 页面和生成桥接没有修改。此前可信设备、终端指纹持久化和校园卡首次恢复保护没有扩大；TUNet 地址不匹配也未被假装成在线成功。

## 当前验收入口

本文原有的 Shuimuli 终端复测命令已退役并删除；此处保留的结果只描述当时的测试范围，不能用于当前源码或线上结论。

当前 Rust 后端回归与真实只读验收请按 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md) 执行。

当时计划共 14 项，不重复读取已通过的校园卡交易、INFO 搜索、图书馆插座或 TUNet；这仅记录历史范围。该历史计划所需认证由用户当时在本机完成；旧报告或已退出进程的内存会话不代表新的会话凭证。

源码与合成测试通过并不证明学校现网已经完全恢复。本轮没有使用真实账号登录或启动 App；所有现网结论必须以用户新的实际报告为准，不要求用户发送密码或验证码。

## 最终交付核验

最终源码中共有 30 项本轮专项测试，均有实际通过输出。测试过程中一份早期“仅验证路由”的新闻样本采用了通用 h1/article，后来明确目标策略后改成真实的 `.box3 table` 无标题模板，并按新用例名重新验证。早期记录没有删除，因此本轮台账新增 31 条记录，其中 1 条已被明确替代；加上原有 397 条，累计台账为 428 条 passed，不应误读为当前 428 项都在本轮重跑。

替换测试曾遇到外层编译等待超时；确认编译进程退出且编译产物已完成后才恢复执行，没有重叠启动另一份编译，也没有把超时计作通过。最终 CLI、all-targets 检查和原生 target 检查均为成功结果。

原生框架已经安装到 `build/macos/Build/Products/Debug/shuimuli.app`，状态 `installed_and_verified`。既有 3,713 个非 Rust 导出保留，Rust/Dart 的 FRB 哈希 `-189388060` 一致，完整 App 的 deep/strict 签名检查通过。Flutter kernel、Dart 动态库和 Flutter 引擎摘要均未变化；旧框架和签名资源保留回滚备份。没有启动 App。

本机 Xcode/CoreSimulator 已有的版本警告保留在日志；构建使用既定的 macOS 12.0 命令行覆盖，没有修改全局 Xcode 或模拟器组件。源码版本标识包括最终测试契约和全部内嵌策略 JSON，终端与原生构建的最终核验记录指向同一源码快照。
